package store

import (
	"context"
	"errors"
	"fmt"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
	"golang.org/x/crypto/bcrypt"
)

// Cuentas sobre la tabla users existente (email = nombre de usuario).
// Los cursos de cada preceptor se guardan en course_preceptors (una fila por día
// hábil, lunes a viernes, en el turno principal del curso). Un curso tiene un solo
// preceptor asignado.

func dbRole(role string) string {
	if role == domain.RoleAdmin {
		return "principal"
	}
	return "preceptor"
}

const sbAccountSelect = `
	SELECT u.id::text, u.email, u.full_name, u.role::text, u.is_active, u.created_at,
	       COALESCE(array_agg(DISTINCT cp.course_id::text) FILTER (WHERE cp.course_id IS NOT NULL), '{}')
	FROM users u
	LEFT JOIN course_preceptors cp ON cp.preceptor_id = u.id`

func scanAccount(row pgx.Row) (domain.Account, error) {
	var a domain.Account
	var role string
	err := row.Scan(&a.ID, &a.Username, &a.FullName, &role, &a.IsActive, &a.CreatedAt, &a.CourseIDs)
	a.Role = mapRole(role)
	if a.CourseIDs == nil {
		a.CourseIDs = []string{}
	}
	return a, err
}

func (p *SupabaseStore) getAccount(ctx context.Context, id string) (domain.Account, error) {
	if !isUUID(id) {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	a, err := scanAccount(p.pool.QueryRow(ctx, sbAccountSelect+` WHERE u.id = $1::text::uuid GROUP BY u.id`, id))
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	return a, err
}

func (p *SupabaseStore) ListAccounts(ctx context.Context) ([]domain.Account, error) {
	rows, err := p.pool.Query(ctx, sbAccountSelect+` GROUP BY u.id ORDER BY u.full_name ASC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Account, 0)
	for rows.Next() {
		a, err := scanAccount(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) CreateAccount(ctx context.Context, in CreateUserInput) (domain.Account, error) {
	hash, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.DefaultCost)
	if err != nil {
		return domain.Account{}, err
	}
	var id string
	err = p.pool.QueryRow(ctx, `
		INSERT INTO users (email, password_hash, full_name, role, is_active)
		VALUES ($1, $2, $3, $4::text::user_role, TRUE) RETURNING id::text`,
		in.Username, string(hash), in.FullName, dbRole(in.Role)).Scan(&id)
	if isUniqueViolation(err) {
		return domain.Account{}, domain.NewError(409, "Ya existe una cuenta con ese usuario.")
	}
	if err != nil {
		return domain.Account{}, err
	}
	return p.getAccount(ctx, id)
}

func (p *SupabaseStore) UpdateAccount(ctx context.Context, id string, in UpdateUserInput) (domain.Account, error) {
	if !isUUID(id) {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	var hash *string
	if in.Password != "" {
		h, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.DefaultCost)
		if err != nil {
			return domain.Account{}, err
		}
		hs := string(h)
		hash = &hs
	}
	tag, err := p.pool.Exec(ctx, `
		UPDATE users
		SET email = $2, full_name = $3, is_active = $4, password_hash = COALESCE($5, password_hash)
		WHERE id = $1::text::uuid`, id, in.Username, in.FullName, in.IsActive, hash)
	if isUniqueViolation(err) {
		return domain.Account{}, domain.NewError(409, "Ya existe una cuenta con ese usuario.")
	}
	if err != nil {
		return domain.Account{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	return p.getAccount(ctx, id)
}

func (p *SupabaseStore) DeleteAccount(ctx context.Context, id string) error {
	if !isUUID(id) {
		return domain.NewError(404, "Cuenta no encontrada.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx, `DELETE FROM course_preceptors WHERE preceptor_id = $1::text::uuid`, id); err != nil {
		return err
	}
	tag, err := tx.Exec(ctx, `DELETE FROM users WHERE id = $1::text::uuid`, id)
	if isForeignKeyViolation(err) {
		return domain.NewError(409, "La cuenta tiene registros asociados (por ejemplo pulseras vinculadas o asistencias cargadas). Deshabilitala en lugar de eliminarla.")
	}
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Cuenta no encontrada.")
	}
	return tx.Commit(ctx)
}

func (p *SupabaseStore) SetPreceptorCourses(ctx context.Context, preceptorID string, courseIDs []string) (domain.Account, error) {
	acc, err := p.getAccount(ctx, preceptorID)
	if err != nil {
		return domain.Account{}, err
	}
	if acc.Role != domain.RoleOperator {
		return domain.Account{}, domain.NewError(400, "Solo se pueden asignar cursos a cuentas de preceptor.")
	}
	for _, c := range courseIDs {
		if !isUUID(c) {
			return domain.Account{}, domain.NewError(400, "Uno de los cursos seleccionados no existe.")
		}
	}

	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Account{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	for _, courseID := range courseIDs {
		var name string
		err := tx.QueryRow(ctx, `SELECT `+sbCourseName+` FROM courses c WHERE c.id = $1::text::uuid`, courseID).Scan(&name)
		if errors.Is(err, pgx.ErrNoRows) {
			return domain.Account{}, domain.NewError(400, "Uno de los cursos seleccionados no existe.")
		}
		if err != nil {
			return domain.Account{}, err
		}
		var other string
		err = tx.QueryRow(ctx, `
			SELECT u.full_name FROM course_preceptors cp JOIN users u ON u.id = cp.preceptor_id
			WHERE cp.course_id = $1::text::uuid AND cp.preceptor_id <> $2::text::uuid LIMIT 1`, courseID, preceptorID).Scan(&other)
		if err == nil {
			return domain.Account{}, domain.Errorf(409, "El curso %s ya está asignado a %s. Quitáselo primero.", name, other)
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return domain.Account{}, err
		}
	}

	if _, err := tx.Exec(ctx, `
		DELETE FROM course_preceptors
		WHERE preceptor_id = $1::text::uuid AND NOT (course_id = ANY($2::text[]::uuid[]))`, preceptorID, courseIDs); err != nil {
		return domain.Account{}, err
	}
	for _, courseID := range courseIDs {
		// Turno principal del curso (si tiene horario cargado); si no, mañana.
		var shift string
		err := tx.QueryRow(ctx, `
			SELECT shift::text FROM time_slots
			WHERE course_id = $1::text::uuid AND activity_type = 'main_shift' AND is_active
			ORDER BY start_time ASC LIMIT 1`, courseID).Scan(&shift)
		if errors.Is(err, pgx.ErrNoRows) {
			shift = "morning"
		} else if err != nil {
			return domain.Account{}, err
		}
		if _, err := tx.Exec(ctx, `
			INSERT INTO course_preceptors (course_id, shift, preceptor_id, day_of_week)
			SELECT $1::text::uuid, $2::text::shift_type, $3::text::uuid, d FROM generate_series(1, 5) AS d
			ON CONFLICT (course_id, shift, day_of_week) DO NOTHING`, courseID, shift, preceptorID); err != nil {
			return domain.Account{}, fmt.Errorf("asignando curso: %w", err)
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Account{}, err
	}
	return p.getAccount(ctx, preceptorID)
}
