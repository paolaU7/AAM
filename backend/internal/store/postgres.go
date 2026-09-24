package store

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/aam/backend/internal/db"
	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

// PostgresStore implements Repository backed by PostgreSQL via pgxpool.
type PostgresStore struct {
	pool *pgxpool.Pool
}

func NewPostgresStore(pool *pgxpool.Pool) *PostgresStore {
	return &PostgresStore{pool: pool}
}

func (p *PostgresStore) Migrate(ctx context.Context) error {
	_, err := p.pool.Exec(ctx, db.SchemaSQL)
	return err
}

func (p *PostgresStore) SeedDemo(ctx context.Context) error {
	var count int
	if err := p.pool.QueryRow(ctx, `SELECT COUNT(*) FROM users`).Scan(&count); err != nil {
		return err
	}

	_, err := p.pool.Exec(ctx, `
		INSERT INTO school_config (id, institution_name, default_start_time, late_tolerance_minutes, absent_after_minutes, pairing_timeout_seconds)
		VALUES (1, 'Escuela Técnica AAM', '07:30', 15, 60, 600)
		ON CONFLICT (id) DO NOTHING
	`)
	if err != nil {
		return err
	}

	if count > 0 {
		return nil
	}

	for _, u := range demoUsers {
		_, err := p.pool.Exec(ctx, `
			INSERT INTO users (id, email, password_hash, full_name, role, is_active)
			VALUES ($1, $2, $3, $4, $5, TRUE)
			ON CONFLICT (email) DO NOTHING
		`, u.ID, u.Email, hashPassword(u.Password), u.FullName, u.Role)
		if err != nil {
			return err
		}
	}

	for _, c := range demoCourses {
		_, err := p.pool.Exec(ctx, `
			INSERT INTO courses (id, name, shift, year_level, division, start_time, late_tolerance_minutes, is_active)
			VALUES ($1, $2, $3, $4, $5, $6, $7, TRUE)
			ON CONFLICT (id) DO NOTHING
		`, c.ID, c.Name, c.Shift, c.YearLevel, c.Division, c.StartTime, c.TolMin)
		if err != nil {
			return err
		}
	}

	for _, s := range demoStudents {
		_, err := p.pool.Exec(ctx, `
			INSERT INTO students (id, first_name, last_name, dni, course_id, is_active)
			VALUES ($1, $2, $3, $4, $5, TRUE)
			ON CONFLICT (id) DO NOTHING
		`, s.ID, s.FirstName, s.LastName, s.DNI, s.CourseID)
		if err != nil {
			return err
		}
		if s.CardUID != "" {
			_, err = p.pool.Exec(ctx, `
				INSERT INTO nfc_cards (id, nfc_uid, student_id, assigned_by)
				VALUES ($1, $2, $3, $4)
				ON CONFLICT (nfc_uid) DO NOTHING
			`, domain.GenerateUUID(), s.CardUID, s.ID, demoUsers[0].ID)
			if err != nil {
				return err
			}
		}
	}

	for _, t := range demoTotems {
		_, err := p.pool.Exec(ctx, `
			INSERT INTO totems (id, name, location, api_key_hash, api_key_prefix, is_revoked)
			VALUES ($1, $2, $3, $4, $5, FALSE)
			ON CONFLICT (id) DO NOTHING
		`, t.ID, t.Name, t.Location, domain.HashAPIKey(t.RawKey), t.RawKey[:12])
		if err != nil {
			return err
		}
	}

	now := time.Now().UTC()
	localNow := now.In(domain.SchoolTZ)
	todayBase := time.Date(localNow.Year(), localNow.Month(), localNow.Day(), 7, 30, 0, 0, domain.SchoolTZ)
	for _, sample := range seedSampleDates(now) {
		ts := todayBase.Add(time.Duration(sample.Minutes) * time.Minute).UTC()
		attDate := domain.AttendanceDateString(ts)
		_, err := p.pool.Exec(ctx, `
			INSERT INTO attendance_records (id, student_id, course_id, totem_id, status, source, entry_timestamp, attendance_date)
			SELECT $1, s.id, s.course_id, $3, $4, $5, $6, $7::date
			FROM students s WHERE s.id = $2
			ON CONFLICT (student_id, attendance_date) DO NOTHING
		`, domain.GenerateULID(ts), sample.StudentID, sample.TotemID, sample.Status, sample.Source, ts, attDate)
		if err != nil {
			return err
		}
	}

	return nil
}

func (p *PostgresStore) GetUserByEmail(ctx context.Context, email string) (*domain.User, error) {
	var u domain.User
	err := p.pool.QueryRow(ctx, `
		SELECT id, email, password_hash, full_name, role, is_active, created_at
		FROM users WHERE LOWER(email) = LOWER($1)
	`, strings.TrimSpace(email)).Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.Role, &u.IsActive, &u.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Usuario no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (p *PostgresStore) GetUserByID(ctx context.Context, id string) (*domain.User, error) {
	var u domain.User
	err := p.pool.QueryRow(ctx, `
		SELECT id, email, password_hash, full_name, role, is_active, created_at
		FROM users WHERE id = $1
	`, id).Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.Role, &u.IsActive, &u.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Usuario no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (p *PostgresStore) GetSchoolConfig(ctx context.Context) (domain.SchoolConfig, error) {
	var cfg domain.SchoolConfig
	err := p.pool.QueryRow(ctx, `
		SELECT institution_name, default_start_time, late_tolerance_minutes, absent_after_minutes, pairing_timeout_seconds, updated_at
		FROM school_config WHERE id = 1
	`).Scan(&cfg.InstitutionName, &cfg.DefaultStartTime, &cfg.LateToleranceMinutes, &cfg.AbsentAfterMinutes, &cfg.PairingTimeoutSeconds, &cfg.UpdatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.SchoolConfig{
			InstitutionName:       "Escuela Técnica AAM",
			DefaultStartTime:      "07:30",
			LateToleranceMinutes:  15,
			AbsentAfterMinutes:    60,
			PairingTimeoutSeconds: 600,
			UpdatedAt:             time.Now().UTC(),
		}, nil
	}
	return cfg, err
}

func (p *PostgresStore) UpdateSchoolConfig(ctx context.Context, cfg domain.SchoolConfig) (domain.SchoolConfig, error) {
	err := p.pool.QueryRow(ctx, `
		INSERT INTO school_config (id, institution_name, default_start_time, late_tolerance_minutes, absent_after_minutes, pairing_timeout_seconds, updated_at)
		VALUES (1, $1, $2, $3, $4, $5, NOW())
		ON CONFLICT (id) DO UPDATE SET
			institution_name = EXCLUDED.institution_name,
			default_start_time = EXCLUDED.default_start_time,
			late_tolerance_minutes = EXCLUDED.late_tolerance_minutes,
			absent_after_minutes = EXCLUDED.absent_after_minutes,
			pairing_timeout_seconds = EXCLUDED.pairing_timeout_seconds,
			updated_at = NOW()
		RETURNING updated_at
	`, cfg.InstitutionName, cfg.DefaultStartTime, cfg.LateToleranceMinutes, cfg.AbsentAfterMinutes, cfg.PairingTimeoutSeconds).Scan(&cfg.UpdatedAt)
	return cfg, err
}

func (p *PostgresStore) ListCourses(ctx context.Context) ([]domain.Course, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT c.id, c.name, c.shift, c.year_level, c.division, c.start_time, c.late_tolerance_minutes,
		       COUNT(s.id) FILTER (WHERE s.is_active),
		       COUNT(nc.id) FILTER (WHERE s.is_active),
		       (SELECT COUNT(*) FROM workshop_groups wg WHERE wg.course_id = c.id),
		       c.is_active, c.created_at
		FROM courses c
		LEFT JOIN students s ON s.course_id = c.id
		LEFT JOIN nfc_cards nc ON nc.student_id = s.id
		GROUP BY c.id
		ORDER BY c.year_level ASC, c.name ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.Course, 0)
	for rows.Next() {
		var c domain.Course
		if err := rows.Scan(&c.ID, &c.Name, &c.Shift, &c.YearLevel, &c.Division, &c.StartTime, &c.LateToleranceMinutes, &c.StudentCount, &c.PairedCount, &c.WorkshopGroupCount, &c.IsActive, &c.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (p *PostgresStore) CreateCourse(ctx context.Context, in CreateCourseInput) (domain.Course, error) {
	c := domain.Course{
		ID:                   domain.GenerateUUID(),
		Name:                 in.Name,
		Shift:                in.Shift,
		YearLevel:            in.YearLevel,
		Division:             in.Division,
		StartTime:            in.StartTime,
		LateToleranceMinutes: in.LateToleranceMinutes,
		IsActive:             true,
	}
	err := p.pool.QueryRow(ctx, `
		INSERT INTO courses (id, name, shift, year_level, division, start_time, late_tolerance_minutes, is_active)
		VALUES ($1, $2, $3, $4, $5, $6, $7, TRUE)
		RETURNING created_at
	`, c.ID, c.Name, c.Shift, c.YearLevel, c.Division, c.StartTime, c.LateToleranceMinutes).Scan(&c.CreatedAt)
	if isUniqueViolation(err) {
		return domain.Course{}, domain.Errorf(409, "Ya existe el curso %s.", c.Name)
	}
	return c, err
}

func (p *PostgresStore) DeleteCourse(ctx context.Context, id string) error {
	tag, err := p.pool.Exec(ctx, `DELETE FROM courses WHERE id = $1`, id)
	if isForeignKeyViolation(err) {
		return domain.NewError(409, "No se puede eliminar un curso que tiene alumnos asignados.")
	}
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Curso no encontrado.")
	}
	return nil
}

func (p *PostgresStore) ListStudents(ctx context.Context, courseID, search string, onlyUnpaired bool) ([]domain.Student, error) {
	query := `
		SELECT s.id, s.first_name, s.last_name, s.dni, s.course_id, c.name, nc.nfc_uid, wg.id, COALESCE('Taller ' || wg.label, ''), s.is_active, s.created_at
		FROM students s
		JOIN courses c ON c.id = s.course_id
		LEFT JOIN nfc_cards nc ON nc.student_id = s.id
		LEFT JOIN workshop_groups wg ON wg.id = s.workshop_group_id
		WHERE 1=1
	`
	args := make([]any, 0, 3)
	idx := 1
	if courseID != "" {
		query += fmt.Sprintf(" AND s.course_id = $%d", idx)
		args = append(args, courseID)
		idx++
	}
	if onlyUnpaired {
		query += " AND nc.nfc_uid IS NULL"
	}
	if q := strings.TrimSpace(search); q != "" {
		query += fmt.Sprintf(" AND (LOWER(s.first_name || ' ' || s.last_name || ' ' || s.dni || ' ' || COALESCE(nc.nfc_uid, '')) LIKE LOWER($%d))", idx)
		args = append(args, "%"+q+"%")
		idx++
	}
	query += " ORDER BY s.last_name ASC, s.first_name ASC"

	rows, err := p.pool.Query(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.Student, 0)
	for rows.Next() {
		var st domain.Student
		if err := rows.Scan(&st.ID, &st.FirstName, &st.LastName, &st.DNI, &st.CourseID, &st.CourseName, &st.NfcUID, &st.WorkshopGroupID, &st.WorkshopGroupName, &st.IsActive, &st.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, st)
	}
	return out, rows.Err()
}

func (p *PostgresStore) GetStudentByID(ctx context.Context, id string) (*domain.Student, error) {
	var st domain.Student
	err := p.pool.QueryRow(ctx, `
		SELECT s.id, s.first_name, s.last_name, s.dni, s.course_id, c.name, nc.nfc_uid, wg.id, COALESCE('Taller ' || wg.label, ''), s.is_active, s.created_at
		FROM students s
		JOIN courses c ON c.id = s.course_id
		LEFT JOIN nfc_cards nc ON nc.student_id = s.id
		LEFT JOIN workshop_groups wg ON wg.id = s.workshop_group_id
		WHERE s.id = $1
	`, id).Scan(&st.ID, &st.FirstName, &st.LastName, &st.DNI, &st.CourseID, &st.CourseName, &st.NfcUID, &st.WorkshopGroupID, &st.WorkshopGroupName, &st.IsActive, &st.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	return &st, nil
}

func (p *PostgresStore) CreateStudent(ctx context.Context, in CreateStudentInput) (domain.Student, error) {
	id := domain.GenerateUUID()
	_, err := p.pool.Exec(ctx, `
		INSERT INTO students (id, first_name, last_name, dni, course_id, is_active)
		VALUES ($1, $2, $3, $4, $5, TRUE)
	`, id, in.FirstName, in.LastName, in.DNI, in.CourseID)
	if isUniqueViolation(err) {
		return domain.Student{}, domain.NewError(409, "Ya existe un alumno registrado con ese DNI.")
	}
	if isForeignKeyViolation(err) {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	if err != nil {
		return domain.Student{}, err
	}
	st, err := p.GetStudentByID(ctx, id)
	if err != nil {
		return domain.Student{}, err
	}
	return *st, nil
}

func (p *PostgresStore) UpdateStudent(ctx context.Context, id string, in UpdateStudentInput) (domain.Student, error) {
	tag, err := p.pool.Exec(ctx, `
		UPDATE students
		SET first_name = $2, last_name = $3, dni = $4, course_id = $5, is_active = $6,
		    workshop_group_id = CASE WHEN course_id = $5 THEN workshop_group_id ELSE NULL END
		WHERE id = $1
	`, id, in.FirstName, in.LastName, in.DNI, in.CourseID, in.IsActive)
	if isUniqueViolation(err) {
		return domain.Student{}, domain.NewError(409, "Otro alumno ya posee ese DNI.")
	}
	if isForeignKeyViolation(err) {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	if err != nil {
		return domain.Student{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	st, err := p.GetStudentByID(ctx, id)
	if err != nil {
		return domain.Student{}, err
	}
	return *st, nil
}

func (p *PostgresStore) DeleteStudent(ctx context.Context, id string) error {
	tag, err := p.pool.Exec(ctx, `DELETE FROM students WHERE id = $1`, id)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	return nil
}

func (p *PostgresStore) FindCardOwner(ctx context.Context, uid string) (*domain.CardOwner, error) {
	var owner domain.CardOwner
	err := p.pool.QueryRow(ctx, `
		SELECT s.id, s.first_name || ' ' || s.last_name, s.dni, c.name
		FROM nfc_cards nc
		JOIN students s ON s.id = nc.student_id
		JOIN courses c ON c.id = s.course_id
		WHERE nc.nfc_uid = $1
	`, uid).Scan(&owner.StudentID, &owner.StudentName, &owner.DNI, &owner.CourseName)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &owner, nil
}

func (p *PostgresStore) AssignCard(ctx context.Context, studentID, uid, assignedBy string, forceReassign bool) (domain.Student, error) {
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Student{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var exists bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM students WHERE id = $1)`, studentID).Scan(&exists); err != nil {
		return domain.Student{}, err
	}
	if !exists {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}

	var prevID, prevName, prevDNI string
	err = tx.QueryRow(ctx, `
		SELECT s.id, s.first_name || ' ' || s.last_name, s.dni
		FROM nfc_cards nc
		JOIN students s ON s.id = nc.student_id
		WHERE nc.nfc_uid = $1
	`, uid).Scan(&prevID, &prevName, &prevDNI)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return domain.Student{}, err
	}
	if err == nil && prevID != studentID {
		if !forceReassign {
			return domain.Student{}, domain.Errorf(409, "La pulsera %s ya pertenece a %s (DNI %s).", uid, prevName, prevDNI)
		}
		if _, err := tx.Exec(ctx, `DELETE FROM nfc_cards WHERE nfc_uid = $1`, uid); err != nil {
			return domain.Student{}, err
		}
	}

	if _, err := tx.Exec(ctx, `DELETE FROM nfc_cards WHERE student_id = $1`, studentID); err != nil {
		return domain.Student{}, err
	}

	var assignedByPtr *string
	if assignedBy != "" {
		assignedByPtr = &assignedBy
	}
	if _, err := tx.Exec(ctx, `
		INSERT INTO nfc_cards (id, nfc_uid, student_id, assigned_by)
		VALUES ($1, $2, $3, $4)
	`, domain.GenerateUUID(), uid, studentID, assignedByPtr); err != nil {
		return domain.Student{}, err
	}

	if err := tx.Commit(ctx); err != nil {
		return domain.Student{}, err
	}
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.Student{}, err
	}
	return *st, nil
}

func (p *PostgresStore) UnlinkCard(ctx context.Context, studentID string) error {
	var exists bool
	if err := p.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM students WHERE id = $1)`, studentID).Scan(&exists); err != nil {
		return err
	}
	if !exists {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	_, err := p.pool.Exec(ctx, `DELETE FROM nfc_cards WHERE student_id = $1`, studentID)
	return err
}

func (p *PostgresStore) ListCards(ctx context.Context) ([]domain.NFCCard, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT nc.id, nc.nfc_uid, nc.student_id, s.first_name || ' ' || s.last_name, s.dni, c.name, COALESCE(nc.assigned_by, ''), nc.assigned_at
		FROM nfc_cards nc
		JOIN students s ON s.id = nc.student_id
		JOIN courses c ON c.id = s.course_id
		ORDER BY nc.assigned_at DESC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.NFCCard, 0)
	for rows.Next() {
		var card domain.NFCCard
		if err := rows.Scan(&card.ID, &card.NfcUID, &card.StudentID, &card.StudentName, &card.StudentDNI, &card.CourseName, &card.AssignedBy, &card.AssignedAt); err != nil {
			return nil, err
		}
		out = append(out, card)
	}
	return out, rows.Err()
}

func (p *PostgresStore) ListTotems(ctx context.Context) ([]domain.Totem, error) {
	today := domain.AttendanceDateString(time.Now().UTC())
	rows, err := p.pool.Query(ctx, `
		SELECT t.id, t.name, t.location, t.api_key_hash, t.api_key_prefix, t.is_revoked, t.last_seen_at,
		       COUNT(ar.id) FILTER (WHERE ar.attendance_date = $1::date),
		       t.created_at
		FROM totems t
		LEFT JOIN attendance_records ar ON ar.totem_id = t.id
		GROUP BY t.id
		ORDER BY t.created_at ASC
	`, today)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.Totem, 0)
	for rows.Next() {
		var t domain.Totem
		if err := rows.Scan(&t.ID, &t.Name, &t.Location, &t.APIKeyHash, &t.APIKeyPrefix, &t.IsRevoked, &t.LastSeenAt, &t.TodayScans, &t.CreatedAt); err != nil {
			return nil, err
		}
		t.Mode = "attendance"
		out = append(out, t)
	}
	return out, rows.Err()
}

func (p *PostgresStore) GetTotemByID(ctx context.Context, id string) (*domain.Totem, error) {
	var t domain.Totem
	err := p.pool.QueryRow(ctx, `
		SELECT id, name, location, api_key_hash, api_key_prefix, is_revoked, last_seen_at, created_at
		FROM totems WHERE id = $1
	`, id).Scan(&t.ID, &t.Name, &t.Location, &t.APIKeyHash, &t.APIKeyPrefix, &t.IsRevoked, &t.LastSeenAt, &t.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Tótem no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	t.Mode = "attendance"
	return &t, nil
}

func (p *PostgresStore) GetTotemByAPIKey(ctx context.Context, rawKey string) (*domain.Totem, error) {
	hash := domain.HashAPIKey(rawKey)
	var t domain.Totem
	err := p.pool.QueryRow(ctx, `
		SELECT id, name, location, api_key_hash, api_key_prefix, is_revoked, last_seen_at, created_at
		FROM totems WHERE api_key_hash = $1
	`, hash).Scan(&t.ID, &t.Name, &t.Location, &t.APIKeyHash, &t.APIKeyPrefix, &t.IsRevoked, &t.LastSeenAt, &t.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(401, "API key de tótem inválida.")
	}
	if err != nil {
		return nil, err
	}
	t.Mode = "attendance"
	return &t, nil
}

func (p *PostgresStore) CreateTotem(ctx context.Context, name, location string) (domain.CreatedTotem, error) {
	raw, prefix, hash := domain.GenerateAPIKey()
	t := domain.Totem{
		ID:           domain.GenerateUUID(),
		Name:         name,
		Location:     location,
		APIKeyHash:   hash,
		APIKeyPrefix: prefix,
		Mode:         "attendance",
	}
	err := p.pool.QueryRow(ctx, `
		INSERT INTO totems (id, name, location, api_key_hash, api_key_prefix, is_revoked)
		VALUES ($1, $2, $3, $4, $5, FALSE)
		RETURNING created_at
	`, t.ID, t.Name, t.Location, t.APIKeyHash, t.APIKeyPrefix).Scan(&t.CreatedAt)
	return domain.CreatedTotem{Totem: t, APIKey: raw}, err
}

func (p *PostgresStore) UpdateTotem(ctx context.Context, id, name, location string) (domain.Totem, error) {
	tag, err := p.pool.Exec(ctx, `UPDATE totems SET name = $2, location = $3 WHERE id = $1`, id, name, location)
	if err != nil {
		return domain.Totem{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	t, err := p.GetTotemByID(ctx, id)
	if err != nil {
		return domain.Totem{}, err
	}
	return *t, nil
}

func (p *PostgresStore) SetTotemRevoked(ctx context.Context, id string, revoked bool) (domain.Totem, error) {
	tag, err := p.pool.Exec(ctx, `UPDATE totems SET is_revoked = $2 WHERE id = $1`, id, revoked)
	if err != nil {
		return domain.Totem{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	t, err := p.GetTotemByID(ctx, id)
	if err != nil {
		return domain.Totem{}, err
	}
	return *t, nil
}

func (p *PostgresStore) RotateTotemKey(ctx context.Context, id string) (domain.CreatedTotem, error) {
	raw, prefix, hash := domain.GenerateAPIKey()
	tag, err := p.pool.Exec(ctx, `
		UPDATE totems SET api_key_hash = $2, api_key_prefix = $3, is_revoked = FALSE WHERE id = $1
	`, id, hash, prefix)
	if err != nil {
		return domain.CreatedTotem{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.CreatedTotem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	t, err := p.GetTotemByID(ctx, id)
	if err != nil {
		return domain.CreatedTotem{}, err
	}
	return domain.CreatedTotem{Totem: *t, APIKey: raw}, nil
}

func (p *PostgresStore) TouchTotem(ctx context.Context, id string, seenAt time.Time) error {
	_, err := p.pool.Exec(ctx, `UPDATE totems SET last_seen_at = $2 WHERE id = $1`, id, seenAt.UTC())
	return err
}

func (p *PostgresStore) IngestDeviceReading(ctx context.Context, in domain.DeviceReadingInput) (domain.DeviceIngestResult, error) {
	// 1. Check ULID replay first.
	var existing domain.AttendanceRecord
	err := p.pool.QueryRow(ctx, `
		SELECT ar.id, ar.student_id, s.first_name || ' ' || s.last_name, s.dni,
		       ar.course_id, c.name, ar.totem_id, COALESCE(t.name, 'Tótem'),
		       ar.status, ar.source, ar.entry_timestamp, TO_CHAR(ar.attendance_date, 'YYYY-MM-DD'), ar.note, ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		LEFT JOIN totems t ON t.id = ar.totem_id
		WHERE ar.id = $1
	`, in.ID).Scan(&existing.ID, &existing.StudentID, &existing.StudentName, &existing.StudentDNI,
		&existing.CourseID, &existing.CourseName, &existing.TotemID, &existing.TotemName,
		&existing.Status, &existing.Source, &existing.EntryTimestamp, &existing.AttendanceDate, &existing.Note, &existing.CreatedAt)
	if err == nil {
		return domain.DeviceIngestResult{
			ID:                existing.ID,
			Stored:            false,
			AlreadyRegistered: true,
			Status:            existing.Status,
			StudentName:       existing.StudentName,
			Record:            &existing,
		}, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return domain.DeviceIngestResult{}, err
	}

	// 2. Resolve student by NFC UID or DNI.
	var studentID, firstName, lastName, dni, courseID, courseName, startTime string
	var courseTol int
	var isActive bool
	source := domain.SourceNFC

	if in.TagUID != "" {
		err = p.pool.QueryRow(ctx, `
			SELECT s.id, s.first_name, s.last_name, s.dni, s.course_id, c.name, c.start_time, c.late_tolerance_minutes, s.is_active
			FROM nfc_cards nc
			JOIN students s ON s.id = nc.student_id
			JOIN courses c ON c.id = s.course_id
			WHERE nc.nfc_uid = $1
		`, in.TagUID).Scan(&studentID, &firstName, &lastName, &dni, &courseID, &courseName, &startTime, &courseTol, &isActive)
	} else {
		source = domain.SourceDNI
		err = p.pool.QueryRow(ctx, `
			SELECT s.id, s.first_name, s.last_name, s.dni, s.course_id, c.name, c.start_time, c.late_tolerance_minutes, s.is_active
			FROM students s
			JOIN courses c ON c.id = s.course_id
			WHERE s.dni = $1
		`, in.DNI).Scan(&studentID, &firstName, &lastName, &dni, &courseID, &courseName, &startTime, &courseTol, &isActive)
	}

	if errors.Is(err, pgx.ErrNoRows) {
		if in.TagUID != "" {
			return domain.DeviceIngestResult{}, domain.NewError(422, "Pulsera NFC no vinculada a ningún alumno.")
		}
		return domain.DeviceIngestResult{}, domain.NewError(422, "DNI no encontrado en el padrón de alumnos.")
	}
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	if !isActive {
		return domain.DeviceIngestResult{}, domain.NewError(422, "El alumno se encuentra inactivo.")
	}

	cfg, err := p.GetSchoolConfig(ctx)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	if startTime == "" {
		startTime = cfg.DefaultStartTime
	}
	if courseTol <= 0 {
		courseTol = cfg.LateToleranceMinutes
	}
	status := domain.ComputeAttendanceStatus(in.EntryTimestamp, startTime, courseTol, cfg.AbsentAfterMinutes)
	attDate := domain.AttendanceDateString(in.EntryTimestamp)

	var totemPtr *string
	if in.TotemID != "" {
		tid := in.TotemID
		totemPtr = &tid
	}

	tag, err := p.pool.Exec(ctx, `
		INSERT INTO attendance_records (id, student_id, course_id, totem_id, status, source, entry_timestamp, attendance_date)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8::date)
		ON CONFLICT DO NOTHING
	`, in.ID, studentID, courseID, totemPtr, status, source, in.EntryTimestamp.UTC(), attDate)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}

	stored := tag.RowsAffected() > 0
	var finalRec domain.AttendanceRecord
	err = p.pool.QueryRow(ctx, `
		SELECT ar.id, ar.student_id, s.first_name || ' ' || s.last_name, s.dni,
		       ar.course_id, c.name, ar.totem_id, COALESCE(t.name, 'Tótem'),
		       ar.status, ar.source, ar.entry_timestamp, TO_CHAR(ar.attendance_date, 'YYYY-MM-DD'), ar.note, ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		LEFT JOIN totems t ON t.id = ar.totem_id
		WHERE ar.student_id = $1 AND ar.attendance_date = $2::date
	`, studentID, attDate).Scan(&finalRec.ID, &finalRec.StudentID, &finalRec.StudentName, &finalRec.StudentDNI,
		&finalRec.CourseID, &finalRec.CourseName, &finalRec.TotemID, &finalRec.TotemName,
		&finalRec.Status, &finalRec.Source, &finalRec.EntryTimestamp, &finalRec.AttendanceDate, &finalRec.Note, &finalRec.CreatedAt)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}

	return domain.DeviceIngestResult{
		ID:                finalRec.ID,
		Stored:            stored,
		AlreadyRegistered: !stored,
		Status:            finalRec.Status,
		StudentName:       finalRec.StudentName,
		Record:            &finalRec,
	}, nil
}

func (p *PostgresStore) ListAttendance(ctx context.Context, filter AttendanceFilter) ([]domain.AttendanceRecord, error) {
	query := `
		SELECT ar.id, ar.student_id, s.first_name || ' ' || s.last_name, s.dni,
		       ar.course_id, c.name, ar.totem_id, COALESCE(t.name, 'Carga Manual'),
		       ar.status, ar.source, ar.entry_timestamp, TO_CHAR(ar.attendance_date, 'YYYY-MM-DD'), ar.note, ar.recorded_by, ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		LEFT JOIN totems t ON t.id = ar.totem_id
		WHERE 1=1
	`
	args := make([]any, 0, 6)
	idx := 1
	if filter.Date != "" {
		query += fmt.Sprintf(" AND ar.attendance_date = $%d::date", idx)
		args = append(args, filter.Date)
		idx++
	}
	if filter.CourseID != "" {
		query += fmt.Sprintf(" AND ar.course_id = $%d", idx)
		args = append(args, filter.CourseID)
		idx++
	}
	if filter.TotemID != "" {
		query += fmt.Sprintf(" AND ar.totem_id = $%d", idx)
		args = append(args, filter.TotemID)
		idx++
	}
	if filter.Status != "" {
		query += fmt.Sprintf(" AND ar.status = $%d", idx)
		args = append(args, filter.Status)
		idx++
	}
	if filter.Source != "" {
		query += fmt.Sprintf(" AND ar.source = $%d", idx)
		args = append(args, filter.Source)
		idx++
	}
	if q := strings.TrimSpace(filter.Search); q != "" {
		query += fmt.Sprintf(" AND LOWER(s.first_name || ' ' || s.last_name || ' ' || s.dni || ' ' || c.name) LIKE LOWER($%d)", idx)
		args = append(args, "%"+q+"%")
		idx++
	}
	query += " ORDER BY ar.entry_timestamp DESC"

	rows, err := p.pool.Query(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.AttendanceRecord, 0)
	for rows.Next() {
		var rec domain.AttendanceRecord
		if err := rows.Scan(&rec.ID, &rec.StudentID, &rec.StudentName, &rec.StudentDNI,
			&rec.CourseID, &rec.CourseName, &rec.TotemID, &rec.TotemName,
			&rec.Status, &rec.Source, &rec.EntryTimestamp, &rec.AttendanceDate, &rec.Note, &rec.RecordedBy, &rec.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}

func (p *PostgresStore) RecordManualAttendance(ctx context.Context, in ManualAttendanceInput) (domain.AttendanceRecord, error) {
	st, err := p.GetStudentByID(ctx, in.StudentID)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	attDate := domain.AttendanceDateString(in.EntryTimestamp)
	id := domain.GenerateULID(in.EntryTimestamp)
	var recByPtr *string
	if in.RecordedBy != "" {
		recByPtr = &in.RecordedBy
	}

	_, err = p.pool.Exec(ctx, `
		INSERT INTO attendance_records (id, student_id, course_id, totem_id, status, source, entry_timestamp, attendance_date, note, recorded_by)
		VALUES ($1, $2, $3, NULL, $4, 'manual', $5, $6::date, $7, $8)
		ON CONFLICT (student_id, attendance_date) DO UPDATE SET
			status = EXCLUDED.status,
			source = 'manual',
			entry_timestamp = EXCLUDED.entry_timestamp,
			note = EXCLUDED.note,
			recorded_by = EXCLUDED.recorded_by
	`, id, st.ID, st.CourseID, in.Status, in.EntryTimestamp.UTC(), attDate, in.Note, recByPtr)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}

	var rec domain.AttendanceRecord
	err = p.pool.QueryRow(ctx, `
		SELECT ar.id, ar.student_id, s.first_name || ' ' || s.last_name, s.dni,
		       ar.course_id, c.name, ar.totem_id, COALESCE(t.name, 'Carga Manual'),
		       ar.status, ar.source, ar.entry_timestamp, TO_CHAR(ar.attendance_date, 'YYYY-MM-DD'), ar.note, ar.recorded_by, ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		LEFT JOIN totems t ON t.id = ar.totem_id
		WHERE ar.student_id = $1 AND ar.attendance_date = $2::date
	`, st.ID, attDate).Scan(&rec.ID, &rec.StudentID, &rec.StudentName, &rec.StudentDNI,
		&rec.CourseID, &rec.CourseName, &rec.TotemID, &rec.TotemName,
		&rec.Status, &rec.Source, &rec.EntryTimestamp, &rec.AttendanceDate, &rec.Note, &rec.RecordedBy, &rec.CreatedAt)
	return rec, err
}

func (p *PostgresStore) UpdateAttendanceStatus(ctx context.Context, id, status, note string) (domain.AttendanceRecord, error) {
	tag, err := p.pool.Exec(ctx, `
		UPDATE attendance_records
		SET status = $2, note = CASE WHEN $3 <> '' THEN $3 ELSE note END
		WHERE id = $1
	`, id, status, note)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.AttendanceRecord{}, domain.NewError(404, "Registro de asistencia no encontrado.")
	}

	var rec domain.AttendanceRecord
	err = p.pool.QueryRow(ctx, `
		SELECT ar.id, ar.student_id, s.first_name || ' ' || s.last_name, s.dni,
		       ar.course_id, c.name, ar.totem_id, COALESCE(t.name, 'Carga Manual'),
		       ar.status, ar.source, ar.entry_timestamp, TO_CHAR(ar.attendance_date, 'YYYY-MM-DD'), ar.note, ar.recorded_by, ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		LEFT JOIN totems t ON t.id = ar.totem_id
		WHERE ar.id = $1
	`, id).Scan(&rec.ID, &rec.StudentID, &rec.StudentName, &rec.StudentDNI,
		&rec.CourseID, &rec.CourseName, &rec.TotemID, &rec.TotemName,
		&rec.Status, &rec.Source, &rec.EntryTimestamp, &rec.AttendanceDate, &rec.Note, &rec.RecordedBy, &rec.CreatedAt)
	return rec, err
}

func (p *PostgresStore) GetDashboardSummary(ctx context.Context, dateStr string) (domain.DashboardSummary, error) {
	if dateStr == "" {
		dateStr = domain.AttendanceDateString(time.Now().UTC())
	}

	summary := domain.DashboardSummary{Date: dateStr}

	if err := p.pool.QueryRow(ctx, `
		SELECT COUNT(*) FILTER (WHERE s.is_active),
		       COUNT(nc.id) FILTER (WHERE s.is_active)
		FROM students s
		LEFT JOIN nfc_cards nc ON nc.student_id = s.id
	`).Scan(&summary.TotalStudents, &summary.PairedStudents); err != nil {
		return summary, err
	}

	if err := p.pool.QueryRow(ctx, `
		SELECT COUNT(*) FILTER (WHERE status = 'present'),
		       COUNT(*) FILTER (WHERE status = 'late'),
		       COUNT(*) FILTER (WHERE status IN ('absent', 'absent_with_presence'))
		FROM attendance_records
		WHERE attendance_date = $1::date
	`, dateStr).Scan(&summary.PresentCount, &summary.LateCount, &summary.AbsentCount); err != nil {
		return summary, err
	}

	if err := p.pool.QueryRow(ctx, `SELECT COUNT(*) FROM totems`).Scan(&summary.TotalTotems); err != nil {
		return summary, err
	}

	rows, err := p.pool.Query(ctx, `
		SELECT c.id, c.name,
		       COUNT(DISTINCT s.id) FILTER (WHERE s.is_active),
		       COUNT(DISTINCT ar.id) FILTER (WHERE ar.status = 'present'),
		       COUNT(DISTINCT ar.id) FILTER (WHERE ar.status = 'late'),
		       COUNT(DISTINCT ar.id) FILTER (WHERE ar.status IN ('absent', 'absent_with_presence'))
		FROM courses c
		LEFT JOIN students s ON s.course_id = c.id
		LEFT JOIN attendance_records ar ON ar.course_id = c.id AND ar.attendance_date = $1::date
		GROUP BY c.id
		ORDER BY c.name ASC
	`, dateStr)
	if err != nil {
		return summary, err
	}
	defer rows.Close()

	for rows.Next() {
		var cs domain.CourseAttendanceStat
		if err := rows.Scan(&cs.CourseID, &cs.CourseName, &cs.Total, &cs.Present, &cs.Late, &cs.Absent); err != nil {
			return summary, err
		}
		summary.CourseBreakdown = append(summary.CourseBreakdown, cs)
	}
	if err := rows.Err(); err != nil {
		return summary, err
	}

	recent, err := p.ListAttendance(ctx, AttendanceFilter{Date: dateStr})
	if err != nil {
		return summary, err
	}
	if len(recent) > 12 {
		recent = recent[:12]
	}
	summary.RecentRecords = recent
	return summary, nil
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505"
}

func isForeignKeyViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23503"
}
