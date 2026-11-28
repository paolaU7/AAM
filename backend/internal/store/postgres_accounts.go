package store

import (
	"context"
	"errors"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
	"golang.org/x/crypto/bcrypt"
)

const pgAccountSelect = `
	SELECT u.id, u.email, u.full_name, u.role, u.is_active, u.created_at,
	       COALESCE(array_agg(pc.course_id ORDER BY pc.course_id) FILTER (WHERE pc.course_id IS NOT NULL), '{}')
	FROM users u
	LEFT JOIN preceptor_courses pc ON pc.preceptor_id = u.id`

func pgScanAccount(row pgx.Row) (domain.Account, error) {
	var a domain.Account
	err := row.Scan(&a.ID, &a.Username, &a.FullName, &a.Role, &a.IsActive, &a.CreatedAt, &a.CourseIDs)
	if a.CourseIDs == nil {
		a.CourseIDs = []string{}
	}
	return a, err
}

func (p *PostgresStore) getAccount(ctx context.Context, id string) (domain.Account, error) {
	a, err := pgScanAccount(p.pool.QueryRow(ctx, pgAccountSelect+` WHERE u.id = $1 GROUP BY u.id`, id))
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Account{}, domain.NewError(404, "Cuenta no encontrada.")
	}
	return a, err
}

func (p *PostgresStore) ListAccounts(ctx context.Context) ([]domain.Account, error) {
	rows, err := p.pool.Query(ctx, pgAccountSelect+` GROUP BY u.id ORDER BY u.full_name ASC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Account, 0)
	for rows.Next() {
		a, err := pgScanAccount(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

func (p *PostgresStore) CreateAccount(ctx context.Context, in CreateUserInput) (domain.Account, error) {
	hash, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.DefaultCost)
	if err != nil {
		return domain.Account{}, err
	}
	id := domain.GenerateUUID()
	_, err = p.pool.Exec(ctx, `
		INSERT INTO users (id, email, password_hash, full_name, role, is_active) VALUES ($1, $2, $3, $4, $5, TRUE)`,
		id, in.Username, string(hash), in.FullName, in.Role)
	if isUniqueViolation(err) {
		return domain.Account{}, domain.NewError(409, "Ya existe una cuenta con ese usuario.")
	}
	if err != nil {
		return domain.Account{}, err
	}
	return p.getAccount(ctx, id)
}

func (p *PostgresStore) UpdateAccount(ctx context.Context, id string, in UpdateUserInput) (domain.Account, error) {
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
		UPDATE users SET email = $2, full_name = $3, is_active = $4, password_hash = COALESCE($5, password_hash)
		WHERE id = $1`, id, in.Username, in.FullName, in.IsActive, hash)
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

func (p *PostgresStore) DeleteAccount(ctx context.Context, id string) error {
	tag, err := p.pool.Exec(ctx, `DELETE FROM users WHERE id = $1`, id)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Cuenta no encontrada.")
	}
	return nil
}

func (p *PostgresStore) SetPreceptorCourses(ctx context.Context, preceptorID string, courseIDs []string) (domain.Account, error) {
	acc, err := p.getAccount(ctx, preceptorID)
	if err != nil {
		return domain.Account{}, err
	}
	if acc.Role != domain.RoleOperator {
		return domain.Account{}, domain.NewError(400, "Solo se pueden asignar cursos a cuentas de preceptor.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Account{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	for _, cid := range courseIDs {
		var name string
		if err := tx.QueryRow(ctx, `SELECT name FROM courses WHERE id = $1`, cid).Scan(&name); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return domain.Account{}, domain.NewError(400, "Uno de los cursos seleccionados no existe.")
			}
			return domain.Account{}, err
		}
		var other string
		err := tx.QueryRow(ctx, `
			SELECT u.full_name FROM preceptor_courses pc JOIN users u ON u.id = pc.preceptor_id
			WHERE pc.course_id = $1 AND pc.preceptor_id <> $2`, cid, preceptorID).Scan(&other)
		if err == nil {
			return domain.Account{}, domain.Errorf(409, "El curso %s ya está asignado a %s. Quitáselo primero.", name, other)
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return domain.Account{}, err
		}
	}
	if _, err := tx.Exec(ctx, `DELETE FROM preceptor_courses WHERE preceptor_id = $1 AND NOT (course_id = ANY($2::text[]))`,
		preceptorID, courseIDs); err != nil {
		return domain.Account{}, err
	}
	for _, cid := range courseIDs {
		if _, err := tx.Exec(ctx, `INSERT INTO preceptor_courses (preceptor_id, course_id) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
			preceptorID, cid); err != nil {
			return domain.Account{}, err
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Account{}, err
	}
	return p.getAccount(ctx, preceptorID)
}
