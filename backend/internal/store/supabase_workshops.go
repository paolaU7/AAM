package store

import (
	"context"
	"errors"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
)

// Grupos de taller sobre la tabla existente workshop_groups (group_label = "A", "B"...).
// La base limita la cantidad de grupos por año/división con division_workshop_structure
// (trigger trg_workshop_groups_limit); AAM ajusta ese límite al crear o eliminar grupos.
// Si un alumno cambia de curso, UpdateStudent le quita el taller (pertenece al curso anterior).

const sbWorkshopSelect = `
	SELECT wg.id::text, wg.course_id::text, wg.group_label,
	       (SELECT COUNT(*) FROM students s WHERE s.workshop_group_id = wg.id AND s.is_active), wg.created_at
	FROM workshop_groups wg`

func scanWorkshop(row pgx.Row) (domain.WorkshopGroup, error) {
	var g domain.WorkshopGroup
	err := row.Scan(&g.ID, &g.CourseID, &g.Label, &g.StudentCount, &g.CreatedAt)
	g.Name = domain.WorkshopGroupName(g.Label)
	return g, err
}

func (p *SupabaseStore) ListWorkshopGroups(ctx context.Context, courseID string) ([]domain.WorkshopGroup, error) {
	if !isUUID(courseID) {
		return nil, domain.NewError(404, "Curso no encontrado.")
	}
	rows, err := p.pool.Query(ctx, sbWorkshopSelect+` WHERE wg.course_id = $1::text::uuid ORDER BY wg.group_label`, courseID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.WorkshopGroup, 0)
	for rows.Next() {
		g, err := scanWorkshop(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, g)
	}
	return out, rows.Err()
}

// syncWorkshopLimit deja el límite de la división en la mayor cantidad de grupos que
// tenga algún curso de ese año y división (como mínimo atLeast).
func syncWorkshopLimit(ctx context.Context, tx pgx.Tx, grade, division, atLeast int) error {
	_, err := tx.Exec(ctx, `
		INSERT INTO division_workshop_structure (grade_year, division, workshop_group_count)
		VALUES ($1, $2, GREATEST($3, (
			SELECT COALESCE(MAX(n), 0) FROM (
				SELECT COUNT(wg.id) AS n FROM courses c LEFT JOIN workshop_groups wg ON wg.course_id = c.id
				WHERE c.grade_year = $1 AND c.division = $2 GROUP BY c.id) t)))
		ON CONFLICT (grade_year, division) DO UPDATE SET workshop_group_count = EXCLUDED.workshop_group_count`,
		grade, division, atLeast)
	return err
}

func (p *SupabaseStore) CreateWorkshopGroup(ctx context.Context, courseID string) (domain.WorkshopGroup, error) {
	if !isUUID(courseID) {
		return domain.WorkshopGroup{}, domain.NewError(404, "Curso no encontrado.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// Bloquea el curso para que dos altas simultáneas no tomen la misma letra.
	var grade, division int
	err = tx.QueryRow(ctx, `SELECT grade_year, division FROM courses WHERE id = $1::text::uuid FOR UPDATE`, courseID).
		Scan(&grade, &division)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.WorkshopGroup{}, domain.NewError(404, "Curso no encontrado.")
	}
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	var count int
	if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM workshop_groups WHERE course_id = $1::text::uuid`, courseID).Scan(&count); err != nil {
		return domain.WorkshopGroup{}, err
	}
	label, err := domain.NextWorkshopLabel(count)
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	if err := syncWorkshopLimit(ctx, tx, grade, division, count+1); err != nil {
		return domain.WorkshopGroup{}, err
	}
	var id string
	err = tx.QueryRow(ctx, `INSERT INTO workshop_groups (course_id, group_label) VALUES ($1::text::uuid, $2) RETURNING id::text`,
		courseID, label).Scan(&id)
	if isUniqueViolation(err) {
		return domain.WorkshopGroup{}, domain.Errorf(409, "El curso ya tiene el %s.", domain.WorkshopGroupName(label))
	}
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.WorkshopGroup{}, err
	}
	return scanWorkshop(p.pool.QueryRow(ctx, sbWorkshopSelect+` WHERE wg.id = $1::text::uuid`, id))
}

func (p *SupabaseStore) DeleteWorkshopGroup(ctx context.Context, groupID string) error {
	if !isUUID(groupID) {
		return domain.NewError(404, "Grupo de taller no encontrado.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var label, lastLabel string
	var grade, division int
	err = tx.QueryRow(ctx, `
		SELECT wg.group_label, c.grade_year, c.division,
		       (SELECT MAX(x.group_label) FROM workshop_groups x WHERE x.course_id = wg.course_id)
		FROM workshop_groups wg JOIN courses c ON c.id = wg.course_id
		WHERE wg.id = $1::text::uuid
		FOR UPDATE OF c`, groupID).Scan(&label, &grade, &division, &lastLabel)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.NewError(404, "Grupo de taller no encontrado.")
	}
	if err != nil {
		return err
	}
	if label != lastLabel {
		return domain.Errorf(409, "Para mantener las letras en orden, solo se puede eliminar el último grupo (%s).",
			domain.WorkshopGroupName(lastLabel))
	}
	var hasAttendance bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM attendance_records WHERE workshop_group_id = $1::text::uuid)`,
		groupID).Scan(&hasAttendance); err != nil {
		return err
	}
	if hasAttendance {
		return domain.NewError(409, "Este grupo ya tiene asistencias registradas y no se puede eliminar.")
	}
	// Los alumnos del grupo quedan sin taller.
	if _, err := tx.Exec(ctx, `UPDATE students SET workshop_group_id = NULL WHERE workshop_group_id = $1::text::uuid`, groupID); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `DELETE FROM workshop_groups WHERE id = $1::text::uuid`, groupID); err != nil {
		if isForeignKeyViolation(err) {
			return domain.NewError(409, "Este grupo tiene registros asociados y no se puede eliminar.")
		}
		return err
	}
	if err := syncWorkshopLimit(ctx, tx, grade, division, 0); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (p *SupabaseStore) SetStudentWorkshopGroup(ctx context.Context, studentID, groupID string) (domain.Student, error) {
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.Student{}, err
	}
	if groupID == "" {
		_, err = p.pool.Exec(ctx, `UPDATE students SET workshop_group_id = NULL WHERE id = $1::text::uuid`, studentID)
	} else {
		if !isUUID(groupID) {
			return domain.Student{}, domain.NewError(400, "El grupo de taller no existe.")
		}
		var groupCourse string
		err = p.pool.QueryRow(ctx, `SELECT course_id::text FROM workshop_groups WHERE id = $1::text::uuid`, groupID).Scan(&groupCourse)
		if errors.Is(err, pgx.ErrNoRows) {
			return domain.Student{}, domain.NewError(400, "El grupo de taller no existe.")
		}
		if err != nil {
			return domain.Student{}, err
		}
		if groupCourse != st.CourseID {
			return domain.Student{}, domain.NewError(400, "El grupo de taller pertenece a otro curso.")
		}
		// students.workshop_group_id es una sola columna: asignar reemplaza el grupo anterior,
		// así un alumno nunca queda en dos grupos. El filtro por curso evita carreras con un cambio de curso.
		_, err = p.pool.Exec(ctx, `
			UPDATE students SET workshop_group_id = $2::text::uuid
			WHERE id = $1::text::uuid AND course_id = $3::text::uuid`, studentID, groupID, groupCourse)
	}
	if err != nil {
		return domain.Student{}, err
	}
	updated, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.Student{}, err
	}
	return *updated, nil
}
