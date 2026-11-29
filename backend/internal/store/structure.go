package store

import (
	"context"
	"fmt"
	"strings"

	"github.com/aam/backend/internal/domain"
)

// Divisiones por año, en los tres almacenamientos.
//   - Supabase: tabla existente year_structure (grade_year, division_count).
//   - PostgreSQL propio: tabla year_structure del esquema de AAM.
//   - Memoria: mapa en memoria.

func blockReduction(year int, courses []string) error {
	return domain.Errorf(409,
		"No se puede reducir %d.º año: existen los cursos %s. Eliminá esos cursos primero (si tienen alumnos, cambiá a los alumnos de curso).",
		year, strings.Join(courses, ", "))
}

// ---------- Supabase ----------

func (p *SupabaseStore) ListDivisionCounts(ctx context.Context) (map[int]int, error) {
	rows, err := p.pool.Query(ctx, `SELECT grade_year, division_count FROM year_structure`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int]int{}
	for rows.Next() {
		var y, n int
		if err := rows.Scan(&y, &n); err != nil {
			return nil, err
		}
		out[y] = n
	}
	return out, rows.Err()
}

func (p *SupabaseStore) SetDivisionCount(ctx context.Context, year, divisions int) error {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	rows, err := tx.Query(ctx, `
		SELECT `+sbCourseName+` FROM courses c
		WHERE c.grade_year = $1 AND c.division > $2
		  AND c.academic_year = COALESCE((SELECT current_academic_year FROM school_settings LIMIT 1), c.academic_year)
		ORDER BY c.division`, year, divisions)
	if err != nil {
		return err
	}
	var blocked []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			rows.Close()
			return err
		}
		blocked = append(blocked, name)
	}
	rows.Close()
	if len(blocked) > 0 {
		return blockReduction(year, blocked)
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO year_structure (grade_year, division_count) VALUES ($1, $2)
		ON CONFLICT (grade_year) DO UPDATE SET division_count = EXCLUDED.division_count`, year, divisions); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// ---------- PostgreSQL propio ----------

func (p *PostgresStore) ListDivisionCounts(ctx context.Context) (map[int]int, error) {
	rows, err := p.pool.Query(ctx, `SELECT grade_year, division_count FROM year_structure`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int]int{}
	for rows.Next() {
		var y, n int
		if err := rows.Scan(&y, &n); err != nil {
			return nil, err
		}
		out[y] = n
	}
	return out, rows.Err()
}

func (p *PostgresStore) SetDivisionCount(ctx context.Context, year, divisions int) error {
	rows, err := p.pool.Query(ctx, `
		SELECT name FROM courses
		WHERE year_level = $1 AND division ~ '^[0-9]+$' AND division::int > $2 ORDER BY division::int`, year, divisions)
	if err != nil {
		return err
	}
	var blocked []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			rows.Close()
			return err
		}
		blocked = append(blocked, name)
	}
	rows.Close()
	if len(blocked) > 0 {
		return blockReduction(year, blocked)
	}
	_, err = p.pool.Exec(ctx, `
		INSERT INTO year_structure (grade_year, division_count) VALUES ($1, $2)
		ON CONFLICT (grade_year) DO UPDATE SET division_count = EXCLUDED.division_count`, year, divisions)
	return err
}

// ---------- Memoria ----------

func (m *MemoryStore) divisions() map[int]int {
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.divisions == nil {
		s.divisions = map[int]int{}
	}
	out := map[int]int{}
	for k, v := range s.divisions {
		out[k] = v
	}
	return out
}

func (m *MemoryStore) ListDivisionCounts(context.Context) (map[int]int, error) {
	return m.divisions(), nil
}

func (m *MemoryStore) SetDivisionCount(_ context.Context, year, divisions int) error {
	m.mu.RLock()
	var blocked []string
	for _, c := range m.courses {
		var d int
		if c.YearLevel == year && func() bool { _, err := fmt.Sscan(c.Division, &d); return err == nil }() && d > divisions {
			blocked = append(blocked, c.Name)
		}
	}
	m.mu.RUnlock()
	if len(blocked) > 0 {
		return blockReduction(year, blocked)
	}
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.divisions == nil {
		s.divisions = map[int]int{}
	}
	s.divisions[year] = divisions
	return nil
}
