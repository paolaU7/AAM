package store

// SupabaseStore implementa Repository sobre el esquema académico que YA existe en la
// base de Supabase (users, courses, specialties, time_slots, students, nfc_bracelets,
// devices, entry_points, attendance_records). No crea ni modifica esas tablas: la única
// tabla propia es aam_settings (ajustes de AAM que el esquema existente no tiene).
//
// Mapeo principal:
//   - users.role: principal -> admin, preceptor -> operator.
//   - courses: nombre "1ro 1ra" (año + división); horario y tolerancia salen
//     del time_slot de turno principal (main_shift) del curso.
//   - students.document_number = DNI.
//   - nfc_bracelets: desvincular deja la pulsera en inventario (student_id = NULL).
//   - devices + entry_points = tótems (ubicación = punto de acceso). La API key se guarda
//     en texto plano, igual que las existentes, para no romper al otro sistema.
//   - attendance_records: la fecha es entry_timestamp en hora de Argentina; una por alumno
//     y día. El enum attendance_source no tiene "dni": las lecturas por DNI desde un tótem
//     se guardan como source='manual' con device_id y se exponen como "dni".
//   - El "último contacto" de cada tótem se lleva en memoria (no hay columna para eso).

import (
	"context"
	"errors"
	"fmt"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	sbTZ = "America/Argentina/Buenos_Aires"

	// Nombre legible del curso (igual que domain.CourseName): 1.º año 1.ª división -> "1ro 1ra".
	sbCourseName = `(c.grade_year::text || CASE c.grade_year WHEN 1 THEN 'ro' WHEN 3 THEN 'ro' WHEN 2 THEN 'do' WHEN 7 THEN 'mo' ELSE 'to' END
		|| ' ' || c.division::text || CASE WHEN c.division IN (1, 3) THEN 'ra' WHEN c.division = 2 THEN 'da'
		   WHEN c.division BETWEEN 4 AND 6 THEN 'ta' WHEN c.division IN (7, 10) THEN 'ma' WHEN c.division = 9 THEN 'na' ELSE 'va' END)`

	// Fecha local (Argentina) de una asistencia.
	sbAttDate = `((ar.entry_timestamp AT TIME ZONE '` + sbTZ + `')::date)`

	sbRecordSelect = `
		SELECT ar.id::text, ar.student_id::text, s.first_name || ' ' || s.last_name, COALESCE(s.document_number, ''),
		       ar.course_id::text, ` + sbCourseName + `, ar.device_id::text,
		       COALESCE(d.name, CASE WHEN ar.device_id IS NULL THEN 'Carga Manual' ELSE 'Tótem' END),
		       ar.status::text,
		       CASE WHEN ar.source = 'manual' AND ar.device_id IS NOT NULL THEN 'dni' ELSE ar.source::text END,
		       ar.entry_timestamp, TO_CHAR(` + sbAttDate + `, 'YYYY-MM-DD'), ar.registered_by::text, COALESCE(ru.full_name, ''), ar.created_at
		FROM attendance_records ar
		JOIN students s ON s.id = ar.student_id
		JOIN courses c ON c.id = ar.course_id
		JOIN specialties sp ON sp.id = c.specialty_id
		LEFT JOIN devices d ON d.id = ar.device_id
		LEFT JOIN users ru ON ru.id = ar.registered_by`

	sbStudentSelect = `
		SELECT s.id::text, s.first_name, s.last_name, COALESCE(s.document_number, ''), s.course_id::text,
		       ` + sbCourseName + `, b.nfc_uid, wg.id::text, COALESCE('Taller ' || wg.group_label, ''), s.is_active, s.created_at
		FROM students s
		JOIN courses c ON c.id = s.course_id
		JOIN specialties sp ON sp.id = c.specialty_id
		LEFT JOIN nfc_bracelets b ON b.student_id = s.id AND b.is_active
		LEFT JOIN workshop_groups wg ON wg.id = s.workshop_group_id`

	sbTotemSelect = `
		SELECT d.id::text, d.name, e.name, d.api_key, (d.is_active AND d.revoked_at IS NULL), d.created_at
		FROM devices d
		JOIN entry_points e ON e.id = d.entry_point_id`

	sbSettingsDDL = `
		CREATE TABLE IF NOT EXISTS aam_settings (
			id                      BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
			institution_name        TEXT NOT NULL,
			default_start_time      TEXT NOT NULL,
			late_tolerance_minutes  INT NOT NULL,
			absent_after_minutes    INT NOT NULL,
			pairing_timeout_seconds INT NOT NULL,
			updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
		)`
)

var uuidRe = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)

func isUUID(s string) bool { return uuidRe.MatchString(strings.TrimSpace(s)) }

// isoWeekday devuelve 1 (lunes) .. 7 (domingo), como time_slots.day_of_week.
func isoWeekday(t time.Time) int {
	wd := int(t.In(domain.SchoolTZ).Weekday())
	if wd == 0 {
		return 7
	}
	return wd
}

func mapRole(dbRole string) string {
	switch dbRole {
	case "principal":
		return domain.RoleAdmin
	default:
		return domain.RoleOperator
	}
}

func isUndefinedTable(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "42P01"
}

type SupabaseStore struct {
	pool *pgxpool.Pool

	mu       sync.RWMutex
	lastSeen map[string]time.Time
}

func NewSupabaseStore(pool *pgxpool.Pool) *SupabaseStore {
	return &SupabaseStore{pool: pool, lastSeen: map[string]time.Time{}}
}

// Migrate solo crea la tabla propia de AAM; nunca toca el esquema existente.
func (p *SupabaseStore) Migrate(ctx context.Context) error {
	_, err := p.pool.Exec(ctx, sbSettingsDDL)
	return err
}

// SeedDemo no carga nada: la base tiene datos reales de otro sistema.
func (p *SupabaseStore) SeedDemo(context.Context) error { return nil }

// ---------- Auth ----------

func (p *SupabaseStore) scanUser(row pgx.Row) (*domain.User, error) {
	var u domain.User
	var role string
	err := row.Scan(&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &role, &u.IsActive, &u.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Usuario no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	u.Role = mapRole(role)
	return &u, nil
}

const sbUserSelect = `SELECT id::text, email, password_hash, full_name, role::text, is_active, created_at FROM users`

func (p *SupabaseStore) GetUserByEmail(ctx context.Context, email string) (*domain.User, error) {
	return p.scanUser(p.pool.QueryRow(ctx, sbUserSelect+` WHERE LOWER(email) = LOWER($1)`, strings.TrimSpace(email)))
}

func (p *SupabaseStore) GetUserByID(ctx context.Context, id string) (*domain.User, error) {
	if !isUUID(id) {
		return nil, domain.NewError(404, "Usuario no encontrado.")
	}
	return p.scanUser(p.pool.QueryRow(ctx, sbUserSelect+` WHERE id = $1::text::uuid`, id))
}

// ---------- Settings ----------

func (p *SupabaseStore) defaultConfig(ctx context.Context) domain.SchoolConfig {
	cfg := domain.SchoolConfig{
		InstitutionName:       "Escuela Técnica",
		DefaultStartTime:      "07:30",
		LateToleranceMinutes:  15,
		AbsentAfterMinutes:    60,
		PairingTimeoutSeconds: 600,
		UpdatedAt:             time.Now().UTC(),
	}
	// Tomamos el horario de ingreso más temprano del turno principal como valor por defecto.
	var start string
	var tol int
	err := p.pool.QueryRow(ctx, `
		SELECT TO_CHAR(start_time, 'HH24:MI'), late_tolerance_minutes
		FROM time_slots WHERE activity_type = 'main_shift' AND is_active
		ORDER BY start_time ASC LIMIT 1`).Scan(&start, &tol)
	if err == nil {
		cfg.DefaultStartTime = start
		if tol > 0 {
			cfg.LateToleranceMinutes = tol
		}
	}
	return cfg
}

func (p *SupabaseStore) GetSchoolConfig(ctx context.Context) (domain.SchoolConfig, error) {
	var cfg domain.SchoolConfig
	err := p.pool.QueryRow(ctx, `
		SELECT institution_name, default_start_time, late_tolerance_minutes, absent_after_minutes, pairing_timeout_seconds, updated_at
		FROM aam_settings WHERE id`).Scan(&cfg.InstitutionName, &cfg.DefaultStartTime, &cfg.LateToleranceMinutes,
		&cfg.AbsentAfterMinutes, &cfg.PairingTimeoutSeconds, &cfg.UpdatedAt)
	if errors.Is(err, pgx.ErrNoRows) || isUndefinedTable(err) {
		return p.defaultConfig(ctx), nil
	}
	return cfg, err
}

func (p *SupabaseStore) UpdateSchoolConfig(ctx context.Context, cfg domain.SchoolConfig) (domain.SchoolConfig, error) {
	if err := p.Migrate(ctx); err != nil {
		return cfg, err
	}
	err := p.pool.QueryRow(ctx, `
		INSERT INTO aam_settings (id, institution_name, default_start_time, late_tolerance_minutes, absent_after_minutes, pairing_timeout_seconds, updated_at)
		VALUES (TRUE, $1, $2, $3, $4, $5, NOW())
		ON CONFLICT (id) DO UPDATE SET
			institution_name = EXCLUDED.institution_name,
			default_start_time = EXCLUDED.default_start_time,
			late_tolerance_minutes = EXCLUDED.late_tolerance_minutes,
			absent_after_minutes = EXCLUDED.absent_after_minutes,
			pairing_timeout_seconds = EXCLUDED.pairing_timeout_seconds,
			updated_at = NOW()
		RETURNING updated_at`,
		cfg.InstitutionName, cfg.DefaultStartTime, cfg.LateToleranceMinutes, cfg.AbsentAfterMinutes, cfg.PairingTimeoutSeconds,
	).Scan(&cfg.UpdatedAt)
	return cfg, err
}

// ---------- Courses ----------

func (p *SupabaseStore) ListCourses(ctx context.Context) ([]domain.Course, error) {
	cfg, _ := p.GetSchoolConfig(ctx)
	rows, err := p.pool.Query(ctx, `
		SELECT c.id::text, `+sbCourseName+`, COALESCE(sl.shift, 'morning'), c.grade_year, c.division::text,
		       COALESCE(sl.start, ''), COALESCE(sl.tol, 0),
		       (SELECT COUNT(*) FROM students s WHERE s.course_id = c.id AND s.is_active),
		       (SELECT COUNT(*) FROM students s JOIN nfc_bracelets b ON b.student_id = s.id AND b.is_active
		         WHERE s.course_id = c.id AND s.is_active),
		       (SELECT COUNT(*) FROM workshop_groups wg WHERE wg.course_id = c.id),
		       c.created_at
		FROM courses c
		JOIN specialties sp ON sp.id = c.specialty_id
		LEFT JOIN LATERAL (
			SELECT ts.shift::text AS shift, TO_CHAR(ts.start_time, 'HH24:MI') AS start, ts.late_tolerance_minutes AS tol
			FROM time_slots ts
			WHERE ts.course_id = c.id AND ts.activity_type = 'main_shift' AND ts.is_active
			ORDER BY (ts.day_of_week = $1) DESC, ts.start_time ASC
			LIMIT 1
		) sl ON TRUE
		WHERE c.academic_year = COALESCE((SELECT current_academic_year FROM school_settings LIMIT 1), c.academic_year)
		ORDER BY c.grade_year ASC, c.division ASC`, isoWeekday(time.Now()))
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := make([]domain.Course, 0)
	for rows.Next() {
		var c domain.Course
		if err := rows.Scan(&c.ID, &c.Name, &c.Shift, &c.YearLevel, &c.Division, &c.StartTime, &c.LateToleranceMinutes,
			&c.StudentCount, &c.PairedCount, &c.WorkshopGroupCount, &c.CreatedAt); err != nil {
			return nil, err
		}
		if c.StartTime == "" {
			c.StartTime = cfg.DefaultStartTime
		}
		if c.LateToleranceMinutes <= 0 {
			c.LateToleranceMinutes = cfg.LateToleranceMinutes
		}
		c.IsActive = true
		out = append(out, c)
	}
	return out, rows.Err()
}

// CreateCourse crea un curso del año lectivo actual a partir de año y división.
// La base exige especialidad: 1ro a 3ro usan "Ciclo Básico" y 4to a 7mo una especialidad
// genérica "Ciclo Superior" (ambas se crean si no existen).
func (p *SupabaseStore) CreateCourse(ctx context.Context, in CreateCourseInput) (domain.Course, error) {
	division, err := strconv.Atoi(in.Division)
	if err != nil {
		return domain.Course{}, domain.NewError(400, "La división debe estar entre 1 y 7.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Course{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	basic := in.YearLevel <= 3
	specName := "Ciclo Superior"
	if basic {
		specName = "Ciclo Básico"
	}
	var specID string
	err = tx.QueryRow(ctx, `
		SELECT id::text FROM specialties
		WHERE is_basic_cycle = $1 AND ($1 OR name = $2)
		ORDER BY (name = $2) DESC, created_at ASC LIMIT 1`, basic, specName).Scan(&specID)
	if errors.Is(err, pgx.ErrNoRows) {
		err = tx.QueryRow(ctx, `INSERT INTO specialties (name, is_basic_cycle) VALUES ($1, $2) RETURNING id::text`,
			specName, basic).Scan(&specID)
	}
	if err != nil {
		return domain.Course{}, err
	}

	c := domain.Course{
		Name:                 in.Name,
		Shift:                in.Shift,
		YearLevel:            in.YearLevel,
		Division:             in.Division,
		StartTime:            in.StartTime,
		LateToleranceMinutes: in.LateToleranceMinutes,
		IsActive:             true,
	}
	err = tx.QueryRow(ctx, `
		INSERT INTO courses (academic_year, grade_year, division, specialty_id)
		VALUES (COALESCE((SELECT current_academic_year FROM school_settings LIMIT 1), EXTRACT(YEAR FROM NOW())::smallint),
		        $1, $2, $3::text::uuid)
		RETURNING id::text, created_at`, in.YearLevel, division, specID).Scan(&c.ID, &c.CreatedAt)
	if isUniqueViolation(err) {
		return domain.Course{}, domain.Errorf(409, "Ya existe el curso %s.", in.Name)
	}
	if err != nil {
		return domain.Course{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Course{}, err
	}
	return c, nil
}

func (p *SupabaseStore) DeleteCourse(ctx context.Context, id string) error {
	if !isUUID(id) {
		return domain.NewError(404, "Curso no encontrado.")
	}
	var inUse bool
	if err := p.pool.QueryRow(ctx, `
		SELECT EXISTS(SELECT 1 FROM students WHERE course_id = $1::text::uuid)
		    OR EXISTS(SELECT 1 FROM attendance_records WHERE course_id = $1::text::uuid)`, id).Scan(&inUse); err != nil {
		return err
	}
	if inUse {
		return domain.NewError(409, "No se puede eliminar un curso que tiene alumnos o asistencias registradas.")
	}
	tag, err := p.pool.Exec(ctx, `DELETE FROM courses WHERE id = $1::text::uuid`, id)
	if isForeignKeyViolation(err) {
		return domain.NewError(409, "No se puede eliminar un curso que tiene alumnos o asistencias registradas.")
	}
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Curso no encontrado.")
	}
	return nil
}

// ---------- Students ----------

func scanStudent(row pgx.Row, st *domain.Student) error {
	return row.Scan(&st.ID, &st.FirstName, &st.LastName, &st.DNI, &st.CourseID, &st.CourseName, &st.NfcUID,
		&st.WorkshopGroupID, &st.WorkshopGroupName, &st.IsActive, &st.CreatedAt)
}

func (p *SupabaseStore) ListStudents(ctx context.Context, courseID, search string, onlyUnpaired bool) ([]domain.Student, error) {
	query := sbStudentSelect + ` WHERE 1=1`
	args := make([]any, 0, 2)
	if courseID != "" {
		if !isUUID(courseID) {
			return []domain.Student{}, nil
		}
		args = append(args, courseID)
		query += fmt.Sprintf(" AND s.course_id = $%d::text::uuid", len(args))
	}
	if onlyUnpaired {
		query += " AND b.nfc_uid IS NULL"
	}
	if q := strings.TrimSpace(search); q != "" {
		args = append(args, "%"+q+"%")
		query += fmt.Sprintf(` AND LOWER(s.first_name || ' ' || s.last_name || ' ' || COALESCE(s.document_number, '') || ' ' || COALESCE(b.nfc_uid, '')) LIKE LOWER($%d)`, len(args))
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
		if err := scanStudent(rows, &st); err != nil {
			return nil, err
		}
		out = append(out, st)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) GetStudentByID(ctx context.Context, id string) (*domain.Student, error) {
	if !isUUID(id) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	var st domain.Student
	err := scanStudent(p.pool.QueryRow(ctx, sbStudentSelect+` WHERE s.id = $1::text::uuid`, id), &st)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	if err != nil {
		return nil, err
	}
	return &st, nil
}

func (p *SupabaseStore) CreateStudent(ctx context.Context, in CreateStudentInput) (domain.Student, error) {
	if !isUUID(in.CourseID) {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	var id string
	err := p.pool.QueryRow(ctx, `
		INSERT INTO students (first_name, last_name, document_number, course_id, is_active)
		VALUES ($1, $2, $3, $4::text::uuid, TRUE)
		RETURNING id::text`, in.FirstName, in.LastName, in.DNI, in.CourseID).Scan(&id)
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

func (p *SupabaseStore) UpdateStudent(ctx context.Context, id string, in UpdateStudentInput) (domain.Student, error) {
	if !isUUID(id) {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	if !isUUID(in.CourseID) {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	tag, err := p.pool.Exec(ctx, `
		UPDATE students
		SET first_name = $2, last_name = $3, document_number = $4, course_id = $5::text::uuid, is_active = $6,
		    workshop_group_id = CASE WHEN course_id = $5::text::uuid THEN workshop_group_id ELSE NULL END
		WHERE id = $1::text::uuid`, id, in.FirstName, in.LastName, in.DNI, in.CourseID, in.IsActive)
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

func (p *SupabaseStore) DeleteStudent(ctx context.Context, id string) error {
	if !isUUID(id) {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// La pulsera vuelve al inventario antes de borrar al alumno.
	if _, err := tx.Exec(ctx, `UPDATE nfc_bracelets SET student_id = NULL WHERE student_id = $1::text::uuid`, id); err != nil {
		return err
	}
	tag, err := tx.Exec(ctx, `DELETE FROM students WHERE id = $1::text::uuid`, id)
	if isForeignKeyViolation(err) {
		return domain.NewError(409, "El alumno tiene asistencias u otros registros asociados. Desactivalo en lugar de eliminarlo.")
	}
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	return tx.Commit(ctx)
}

// ---------- Pulseras NFC ----------

func (p *SupabaseStore) FindCardOwner(ctx context.Context, uid string) (*domain.CardOwner, error) {
	var owner domain.CardOwner
	err := p.pool.QueryRow(ctx, `
		SELECT s.id::text, s.first_name || ' ' || s.last_name, COALESCE(s.document_number, ''), `+sbCourseName+`
		FROM nfc_bracelets b
		JOIN students s ON s.id = b.student_id
		JOIN courses c ON c.id = s.course_id
		JOIN specialties sp ON sp.id = c.specialty_id
		WHERE b.nfc_uid = $1 AND b.is_active`, uid).Scan(&owner.StudentID, &owner.StudentName, &owner.DNI, &owner.CourseName)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &owner, nil
}

func (p *SupabaseStore) AssignCard(ctx context.Context, studentID, uid, assignedBy string, forceReassign bool) (domain.Student, error) {
	if !isUUID(studentID) {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	if !isUUID(assignedBy) {
		return domain.Student{}, domain.NewError(400, "No se pudo identificar al usuario que vincula la pulsera.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Student{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var exists bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM students WHERE id = $1::text::uuid)`, studentID).Scan(&exists); err != nil {
		return domain.Student{}, err
	}
	if !exists {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}

	var prevID, prevName, prevDNI string
	err = tx.QueryRow(ctx, `
		SELECT s.id::text, s.first_name || ' ' || s.last_name, COALESCE(s.document_number, '')
		FROM nfc_bracelets b JOIN students s ON s.id = b.student_id
		WHERE b.nfc_uid = $1 AND b.is_active`, uid).Scan(&prevID, &prevName, &prevDNI)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return domain.Student{}, err
	}
	if err == nil && prevID != studentID && !forceReassign {
		return domain.Student{}, domain.Errorf(409, "La pulsera %s ya pertenece a %s (DNI %s).", uid, prevName, prevDNI)
	}

	// Si el alumno ya tenía otra pulsera, esa vuelve al inventario.
	if _, err := tx.Exec(ctx, `
		UPDATE nfc_bracelets SET student_id = NULL
		WHERE student_id = $1::text::uuid AND nfc_uid <> $2`, studentID, uid); err != nil {
		return domain.Student{}, err
	}
	// Alta o reasignación de la pulsera (si ya existía en inventario se reutiliza).
	if _, err := tx.Exec(ctx, `
		INSERT INTO nfc_bracelets (nfc_uid, student_id, assigned_by, assigned_at, is_active)
		VALUES ($1, $2::text::uuid, $3::text::uuid, NOW(), TRUE)
		ON CONFLICT (nfc_uid) DO UPDATE SET
			student_id = EXCLUDED.student_id,
			assigned_by = EXCLUDED.assigned_by,
			assigned_at = NOW(),
			is_active = TRUE`, uid, studentID, assignedBy); err != nil {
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

func (p *SupabaseStore) UnlinkCard(ctx context.Context, studentID string) error {
	if _, err := p.GetStudentByID(ctx, studentID); err != nil {
		return err
	}
	_, err := p.pool.Exec(ctx, `UPDATE nfc_bracelets SET student_id = NULL WHERE student_id = $1::text::uuid`, studentID)
	return err
}

func (p *SupabaseStore) ListCards(ctx context.Context) ([]domain.NFCCard, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT b.id::text, b.nfc_uid, s.id::text, s.first_name || ' ' || s.last_name, COALESCE(s.document_number, ''),
		       `+sbCourseName+`, b.assigned_by::text, b.assigned_at
		FROM nfc_bracelets b
		JOIN students s ON s.id = b.student_id
		JOIN courses c ON c.id = s.course_id
		JOIN specialties sp ON sp.id = c.specialty_id
		WHERE b.is_active
		ORDER BY b.assigned_at DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.NFCCard, 0)
	for rows.Next() {
		var card domain.NFCCard
		if err := rows.Scan(&card.ID, &card.NfcUID, &card.StudentID, &card.StudentName, &card.StudentDNI,
			&card.CourseName, &card.AssignedBy, &card.AssignedAt); err != nil {
			return nil, err
		}
		out = append(out, card)
	}
	return out, rows.Err()
}

// ---------- Tótems (devices + entry_points) ----------

func (p *SupabaseStore) finishTotem(t *domain.Totem, rawKey string, active bool) {
	t.APIKeyHash = domain.HashAPIKey(rawKey)
	if len(rawKey) > 12 {
		t.APIKeyPrefix = rawKey[:12]
	} else {
		t.APIKeyPrefix = rawKey
	}
	t.IsRevoked = !active
	t.Mode = "attendance"
	p.mu.RLock()
	if ts, ok := p.lastSeen[t.ID]; ok {
		seen := ts
		t.LastSeenAt = &seen
	}
	p.mu.RUnlock()
}

func (p *SupabaseStore) scanTotem(row pgx.Row) (*domain.Totem, error) {
	var t domain.Totem
	var rawKey string
	var active bool
	err := row.Scan(&t.ID, &t.Name, &t.Location, &rawKey, &active, &t.CreatedAt)
	if err != nil {
		return nil, err
	}
	p.finishTotem(&t, rawKey, active)
	return &t, nil
}

func (p *SupabaseStore) ListTotems(ctx context.Context) ([]domain.Totem, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT d.id::text, d.name, e.name, d.api_key, (d.is_active AND d.revoked_at IS NULL), d.created_at,
		       (SELECT COUNT(*) FROM attendance_records ar
		         WHERE ar.device_id = d.id AND `+sbAttDate+` = $1::date)
		FROM devices d
		JOIN entry_points e ON e.id = d.entry_point_id
		ORDER BY d.created_at ASC`, domain.AttendanceDateString(time.Now().UTC()))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Totem, 0)
	for rows.Next() {
		var t domain.Totem
		var rawKey string
		var active bool
		if err := rows.Scan(&t.ID, &t.Name, &t.Location, &rawKey, &active, &t.CreatedAt, &t.TodayScans); err != nil {
			return nil, err
		}
		p.finishTotem(&t, rawKey, active)
		out = append(out, t)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) GetTotemByID(ctx context.Context, id string) (*domain.Totem, error) {
	if !isUUID(id) {
		return nil, domain.NewError(404, "Tótem no encontrado.")
	}
	t, err := p.scanTotem(p.pool.QueryRow(ctx, sbTotemSelect+` WHERE d.id = $1::text::uuid`, id))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(404, "Tótem no encontrado.")
	}
	return t, err
}

func (p *SupabaseStore) GetTotemByAPIKey(ctx context.Context, rawKey string) (*domain.Totem, error) {
	t, err := p.scanTotem(p.pool.QueryRow(ctx, sbTotemSelect+` WHERE d.api_key = $1`, strings.TrimSpace(rawKey)))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, domain.NewError(401, "API key de tótem inválida.")
	}
	return t, err
}

// entryPointID busca el punto de acceso por nombre y lo crea si no existe.
func entryPointID(ctx context.Context, q interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}, location string) (string, error) {
	name := strings.TrimSpace(location)
	if name == "" {
		name = "Sin ubicación"
	}
	var id string
	err := q.QueryRow(ctx, `SELECT id::text FROM entry_points WHERE LOWER(name) = LOWER($1) ORDER BY created_at LIMIT 1`, name).Scan(&id)
	if err == nil {
		return id, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return "", err
	}
	err = q.QueryRow(ctx, `INSERT INTO entry_points (name) VALUES ($1) RETURNING id::text`, name).Scan(&id)
	return id, err
}

func (p *SupabaseStore) CreateTotem(ctx context.Context, name, location string) (domain.CreatedTotem, error) {
	raw, _, _ := domain.GenerateAPIKey()
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.CreatedTotem{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	epID, err := entryPointID(ctx, tx, location)
	if err != nil {
		return domain.CreatedTotem{}, err
	}
	var id string
	if err := tx.QueryRow(ctx, `
		INSERT INTO devices (entry_point_id, name, api_key, is_active)
		VALUES ($1::text::uuid, $2, $3, TRUE) RETURNING id::text`, epID, name, raw).Scan(&id); err != nil {
		return domain.CreatedTotem{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.CreatedTotem{}, err
	}
	t, err := p.GetTotemByID(ctx, id)
	if err != nil {
		return domain.CreatedTotem{}, err
	}
	return domain.CreatedTotem{Totem: *t, APIKey: raw}, nil
}

func (p *SupabaseStore) UpdateTotem(ctx context.Context, id, name, location string) (domain.Totem, error) {
	if !isUUID(id) {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.Totem{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	epID, err := entryPointID(ctx, tx, location)
	if err != nil {
		return domain.Totem{}, err
	}
	tag, err := tx.Exec(ctx, `UPDATE devices SET name = $2, entry_point_id = $3::text::uuid WHERE id = $1::text::uuid`, id, name, epID)
	if err != nil {
		return domain.Totem{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Totem{}, err
	}
	t, err := p.GetTotemByID(ctx, id)
	if err != nil {
		return domain.Totem{}, err
	}
	return *t, nil
}

func (p *SupabaseStore) SetTotemRevoked(ctx context.Context, id string, revoked bool) (domain.Totem, error) {
	if !isUUID(id) {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	tag, err := p.pool.Exec(ctx, `
		UPDATE devices
		SET is_active = NOT $2, revoked_at = CASE WHEN $2 THEN NOW() ELSE NULL END
		WHERE id = $1::text::uuid`, id, revoked)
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

func (p *SupabaseStore) RotateTotemKey(ctx context.Context, id string) (domain.CreatedTotem, error) {
	if !isUUID(id) {
		return domain.CreatedTotem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	raw, _, _ := domain.GenerateAPIKey()
	tag, err := p.pool.Exec(ctx, `
		UPDATE devices SET api_key = $2, is_active = TRUE, revoked_at = NULL WHERE id = $1::text::uuid`, id, raw)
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

func (p *SupabaseStore) TouchTotem(_ context.Context, id string, seenAt time.Time) error {
	p.mu.Lock()
	p.lastSeen[id] = seenAt.UTC()
	p.mu.Unlock()
	return nil
}

// ---------- Asistencia ----------

func scanRecord(row pgx.Row, rec *domain.AttendanceRecord) error {
	return row.Scan(&rec.ID, &rec.StudentID, &rec.StudentName, &rec.StudentDNI,
		&rec.CourseID, &rec.CourseName, &rec.TotemID, &rec.TotemName,
		&rec.Status, &rec.Source, &rec.EntryTimestamp, &rec.AttendanceDate, &rec.RecordedBy, &rec.RecordedByName, &rec.CreatedAt)
}

func (p *SupabaseStore) getRecord(ctx context.Context, q interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}, id string) (domain.AttendanceRecord, error) {
	var rec domain.AttendanceRecord
	err := scanRecord(q.QueryRow(ctx, sbRecordSelect+` WHERE ar.id = $1`, id), &rec)
	return rec, err
}

// courseSlot devuelve el horario de ingreso del curso para el día de la semana dado.
// slotID solo se informa si el time_slot corresponde exactamente a ese día.
func (p *SupabaseStore) courseSlot(ctx context.Context, courseID string, weekday int) (slotID *string, start string, tol int) {
	var id string
	var day int
	err := p.pool.QueryRow(ctx, `
		SELECT id::text, day_of_week, TO_CHAR(start_time, 'HH24:MI'), late_tolerance_minutes
		FROM time_slots
		WHERE course_id = $1::text::uuid AND activity_type = 'main_shift' AND is_active
		ORDER BY (day_of_week = $2) DESC, start_time ASC
		LIMIT 1`, courseID, weekday).Scan(&id, &day, &start, &tol)
	if err != nil {
		return nil, "", 0
	}
	if day == weekday {
		slotID = &id
	}
	return slotID, start, tol
}

// lockStudentDay serializa los registros de un alumno en un día (una asistencia por día).
func lockStudentDay(ctx context.Context, tx pgx.Tx, studentID, date string) error {
	_, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext('aam-att:' || $1 || ':' || $2))`, studentID, date)
	return err
}

func findDayRecord(ctx context.Context, tx pgx.Tx, studentID, date string) (string, error) {
	var id string
	err := tx.QueryRow(ctx, `
		SELECT ar.id::text FROM attendance_records ar
		WHERE ar.student_id = $1::text::uuid AND `+sbAttDate+` = $2::date
		ORDER BY ar.entry_timestamp ASC LIMIT 1`, studentID, date).Scan(&id)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", nil
	}
	return id, err
}

func (p *SupabaseStore) IngestDeviceReading(ctx context.Context, in domain.DeviceReadingInput) (domain.DeviceIngestResult, error) {
	// 1. Reintento del mismo ULID (idempotencia del buffer offline del lector).
	if existing, err := p.getRecord(ctx, p.pool, in.ID); err == nil {
		return domain.DeviceIngestResult{ID: existing.ID, AlreadyRegistered: true, Status: existing.Status,
			StudentName: existing.StudentName, Record: &existing}, nil
	} else if !errors.Is(err, pgx.ErrNoRows) {
		return domain.DeviceIngestResult{}, err
	}

	// 2. Resolver alumno por pulsera o por DNI.
	var studentID, fullName, courseID string
	var isActive bool
	source := domain.SourceNFC
	var err error
	if in.TagUID != "" {
		err = p.pool.QueryRow(ctx, `
			SELECT s.id::text, s.first_name || ' ' || s.last_name, s.course_id::text, s.is_active
			FROM nfc_bracelets b JOIN students s ON s.id = b.student_id
			WHERE b.nfc_uid = $1 AND b.is_active`, in.TagUID).Scan(&studentID, &fullName, &courseID, &isActive)
	} else {
		source = domain.SourceDNI
		err = p.pool.QueryRow(ctx, `
			SELECT id::text, first_name || ' ' || last_name, course_id::text, is_active
			FROM students WHERE document_number = $1`, in.DNI).Scan(&studentID, &fullName, &courseID, &isActive)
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

	// 3. Estado según el horario del curso para ese día.
	cfg, err := p.GetSchoolConfig(ctx)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	slotID, start, tol := p.courseSlot(ctx, courseID, isoWeekday(in.EntryTimestamp))
	if start == "" {
		start = cfg.DefaultStartTime
	}
	if tol <= 0 {
		tol = cfg.LateToleranceMinutes
	}
	status := domain.ComputeAttendanceStatus(in.EntryTimestamp, start, tol, cfg.AbsentAfterMinutes)
	attDate := domain.AttendanceDateString(in.EntryTimestamp)

	dbSource := "nfc"
	if source == domain.SourceDNI {
		dbSource = "manual" // el enum no tiene "dni": manual + device_id = lectura por DNI en tótem
	}
	var devicePtr *string
	if isUUID(in.TotemID) {
		tid := in.TotemID
		devicePtr = &tid
	}

	// 4. Una asistencia por alumno y día.
	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := lockStudentDay(ctx, tx, studentID, attDate); err != nil {
		return domain.DeviceIngestResult{}, err
	}
	recID, err := findDayRecord(ctx, tx, studentID, attDate)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	stored := false
	if recID == "" {
		if _, err := tx.Exec(ctx, `
			INSERT INTO attendance_records (id, student_id, course_id, time_slot_id, device_id, status, source, entry_timestamp)
			VALUES ($1, $2::text::uuid, $3::text::uuid, $4::text::uuid, $5::text::uuid,
			        $6::text::attendance_status, $7::text::attendance_source, $8)`,
			in.ID, studentID, courseID, slotID, devicePtr, status, dbSource, in.EntryTimestamp.UTC()); err != nil {
			return domain.DeviceIngestResult{}, err
		}
		recID, stored = in.ID, true
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.DeviceIngestResult{}, err
	}

	rec, err := p.getRecord(ctx, p.pool, recID)
	if err != nil {
		return domain.DeviceIngestResult{}, err
	}
	return domain.DeviceIngestResult{ID: rec.ID, Stored: stored, AlreadyRegistered: !stored, Status: rec.Status,
		StudentName: rec.StudentName, Record: &rec}, nil
}

func (p *SupabaseStore) ListAttendance(ctx context.Context, filter AttendanceFilter) ([]domain.AttendanceRecord, error) {
	query := sbRecordSelect + ` WHERE 1=1`
	args := make([]any, 0, 6)
	add := func(cond string, v any) {
		args = append(args, v)
		query += fmt.Sprintf(cond, len(args))
	}
	if filter.Date != "" {
		add(" AND "+sbAttDate+" = $%d::date", filter.Date)
	}
	if filter.CourseID != "" {
		if !isUUID(filter.CourseID) {
			return []domain.AttendanceRecord{}, nil
		}
		add(" AND ar.course_id = $%d::text::uuid", filter.CourseID)
	}
	if filter.TotemID != "" {
		if !isUUID(filter.TotemID) {
			return []domain.AttendanceRecord{}, nil
		}
		add(" AND ar.device_id = $%d::text::uuid", filter.TotemID)
	}
	if filter.Status != "" {
		add(" AND ar.status::text = $%d", filter.Status)
	}
	switch filter.Source {
	case "":
	case domain.SourceDNI:
		query += " AND ar.source = 'manual' AND ar.device_id IS NOT NULL"
	case domain.SourceManual:
		query += " AND ar.source = 'manual' AND ar.device_id IS NULL"
	default:
		add(" AND ar.source::text = $%d", filter.Source)
	}
	if q := strings.TrimSpace(filter.Search); q != "" {
		add(` AND LOWER(s.first_name || ' ' || s.last_name || ' ' || COALESCE(s.document_number, '') || ' ' || `+sbCourseName+`) LIKE LOWER($%d)`, "%"+q+"%")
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
		if err := scanRecord(rows, &rec); err != nil {
			return nil, err
		}
		out = append(out, rec)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) RecordManualAttendance(ctx context.Context, in ManualAttendanceInput) (domain.AttendanceRecord, error) {
	st, err := p.GetStudentByID(ctx, in.StudentID)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	attDate := domain.AttendanceDateString(in.EntryTimestamp)
	var recByPtr *string
	if isUUID(in.RecordedBy) {
		recByPtr = &in.RecordedBy
	}
	slotID, _, _ := p.courseSlot(ctx, st.CourseID, isoWeekday(in.EntryTimestamp))

	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := lockStudentDay(ctx, tx, st.ID, attDate); err != nil {
		return domain.AttendanceRecord{}, err
	}
	recID, err := findDayRecord(ctx, tx, st.ID, attDate)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	if recID != "" {
		_, err = tx.Exec(ctx, `
			UPDATE attendance_records
			SET status = $2::text::attendance_status, source = 'manual', device_id = NULL,
			    entry_timestamp = $3, registered_by = $4::text::uuid
			WHERE id = $1`, recID, in.Status, in.EntryTimestamp.UTC(), recByPtr)
	} else {
		recID = domain.GenerateULID(in.EntryTimestamp)
		_, err = tx.Exec(ctx, `
			INSERT INTO attendance_records (id, student_id, course_id, time_slot_id, registered_by, status, source, entry_timestamp)
			VALUES ($1, $2::text::uuid, $3::text::uuid, $4::text::uuid, $5::text::uuid, $6::text::attendance_status, 'manual', $7)`,
			recID, st.ID, st.CourseID, slotID, recByPtr, in.Status, in.EntryTimestamp.UTC())
	}
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.AttendanceRecord{}, err
	}
	return p.getRecord(ctx, p.pool, recID)
}

func (p *SupabaseStore) UpdateAttendanceStatus(ctx context.Context, id, status, _ string) (domain.AttendanceRecord, error) {
	tag, err := p.pool.Exec(ctx, `UPDATE attendance_records SET status = $2::text::attendance_status WHERE id = $1`, id, status)
	if err != nil {
		return domain.AttendanceRecord{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.AttendanceRecord{}, domain.NewError(404, "Registro de asistencia no encontrado.")
	}
	return p.getRecord(ctx, p.pool, id)
}

func (p *SupabaseStore) GetDashboardSummary(ctx context.Context, dateStr string) (domain.DashboardSummary, error) {
	if dateStr == "" {
		dateStr = domain.AttendanceDateString(time.Now().UTC())
	}
	summary := domain.DashboardSummary{Date: dateStr}

	if err := p.pool.QueryRow(ctx, `
		SELECT COUNT(*) FILTER (WHERE s.is_active), COUNT(b.id) FILTER (WHERE s.is_active)
		FROM students s LEFT JOIN nfc_bracelets b ON b.student_id = s.id AND b.is_active`,
	).Scan(&summary.TotalStudents, &summary.PairedStudents); err != nil {
		return summary, err
	}
	if err := p.pool.QueryRow(ctx, `
		SELECT COUNT(*) FILTER (WHERE ar.status = 'present'),
		       COUNT(*) FILTER (WHERE ar.status = 'late'),
		       COUNT(*) FILTER (WHERE ar.status IN ('absent', 'absent_with_presence'))
		FROM attendance_records ar WHERE `+sbAttDate+` = $1::date`, dateStr,
	).Scan(&summary.PresentCount, &summary.LateCount, &summary.AbsentCount); err != nil {
		return summary, err
	}
	if err := p.pool.QueryRow(ctx, `SELECT COUNT(*) FROM devices`).Scan(&summary.TotalTotems); err != nil {
		return summary, err
	}

	rows, err := p.pool.Query(ctx, `
		SELECT c.id::text, `+sbCourseName+`,
		       (SELECT COUNT(*) FROM students s WHERE s.course_id = c.id AND s.is_active),
		       COUNT(ar.id) FILTER (WHERE ar.status = 'present'),
		       COUNT(ar.id) FILTER (WHERE ar.status = 'late'),
		       COUNT(ar.id) FILTER (WHERE ar.status IN ('absent', 'absent_with_presence'))
		FROM courses c
		JOIN specialties sp ON sp.id = c.specialty_id
		LEFT JOIN attendance_records ar ON ar.course_id = c.id AND `+sbAttDate+` = $1::date
		WHERE c.academic_year = COALESCE((SELECT current_academic_year FROM school_settings LIMIT 1), c.academic_year)
		GROUP BY c.id, sp.name
		ORDER BY c.grade_year ASC, c.division ASC`, dateStr)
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

var _ Repository = (*SupabaseStore)(nil)
