package store

import (
	"context"
	"errors"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
)

const pgWorkshopSelect = `
	SELECT wg.id, wg.course_id, wg.label,
	       (SELECT COUNT(*) FROM students s WHERE s.workshop_group_id = wg.id AND s.is_active), wg.created_at
	FROM workshop_groups wg`

func pgScanWorkshop(row pgx.Row) (domain.WorkshopGroup, error) {
	var g domain.WorkshopGroup
	err := row.Scan(&g.ID, &g.CourseID, &g.Label, &g.StudentCount, &g.CreatedAt)
	g.Name = domain.WorkshopGroupName(g.Label)
	return g, err
}

func (p *PostgresStore) ListWorkshopGroups(ctx context.Context, courseID string) ([]domain.WorkshopGroup, error) {
	var exists bool
	if err := p.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM courses WHERE id = $1)`, courseID).Scan(&exists); err != nil {
		return nil, err
	}
	if !exists {
		return nil, domain.NewError(404, "Curso no encontrado.")
	}
	rows, err := p.pool.Query(ctx, pgWorkshopSelect+` WHERE wg.course_id = $1 ORDER BY wg.label`, courseID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.WorkshopGroup, 0)
	for rows.Next() {
		g, err := pgScanWorkshop(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, g)
	}
	return out, rows.Err()
}

func (p *PostgresStore) CreateWorkshopGroup(ctx context.Context, courseID string) (domain.WorkshopGroup, error) {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var id string
	if err := tx.QueryRow(ctx, `SELECT id FROM courses WHERE id = $1 FOR UPDATE`, courseID).Scan(&id); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return domain.WorkshopGroup{}, domain.NewError(404, "Curso no encontrado.")
		}
		return domain.WorkshopGroup{}, err
	}
	var count int
	if err := tx.QueryRow(ctx, `SELECT COUNT(*) FROM workshop_groups WHERE course_id = $1`, courseID).Scan(&count); err != nil {
		return domain.WorkshopGroup{}, err
	}
	label, err := domain.NextWorkshopLabel(count)
	if err != nil {
		return domain.WorkshopGroup{}, err
	}
	gid := domain.GenerateUUID()
	if _, err := tx.Exec(ctx, `INSERT INTO workshop_groups (id, course_id, label) VALUES ($1, $2, $3)`, gid, courseID, label); err != nil {
		if isUniqueViolation(err) {
			return domain.WorkshopGroup{}, domain.Errorf(409, "El curso ya tiene el %s.", domain.WorkshopGroupName(label))
		}
		return domain.WorkshopGroup{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.WorkshopGroup{}, err
	}
	return pgScanWorkshop(p.pool.QueryRow(ctx, pgWorkshopSelect+` WHERE wg.id = $1`, gid))
}

func (p *PostgresStore) DeleteWorkshopGroup(ctx context.Context, groupID string) error {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var label, lastLabel string
	err = tx.QueryRow(ctx, `
		SELECT wg.label, (SELECT MAX(x.label) FROM workshop_groups x WHERE x.course_id = wg.course_id)
		FROM workshop_groups wg WHERE wg.id = $1`, groupID).Scan(&label, &lastLabel)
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
	// ON DELETE SET NULL deja a los alumnos del grupo sin taller.
	if _, err := tx.Exec(ctx, `DELETE FROM workshop_groups WHERE id = $1`, groupID); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

func (p *PostgresStore) SetStudentWorkshopGroup(ctx context.Context, studentID, groupID string) (domain.Student, error) {
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.Student{}, err
	}
	if groupID == "" {
		_, err = p.pool.Exec(ctx, `UPDATE students SET workshop_group_id = NULL WHERE id = $1`, studentID)
	} else {
		var groupCourse string
		err = p.pool.QueryRow(ctx, `SELECT course_id FROM workshop_groups WHERE id = $1`, groupID).Scan(&groupCourse)
		if errors.Is(err, pgx.ErrNoRows) {
			return domain.Student{}, domain.NewError(400, "El grupo de taller no existe.")
		}
		if err != nil {
			return domain.Student{}, err
		}
		if groupCourse != st.CourseID {
			return domain.Student{}, domain.NewError(400, "El grupo de taller pertenece a otro curso.")
		}
		_, err = p.pool.Exec(ctx, `UPDATE students SET workshop_group_id = $2 WHERE id = $1 AND course_id = $3`,
			studentID, groupID, groupCourse)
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
