package store

import (
	"context"
	"errors"
	"sync"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
)

// Panel de preceptores sobre el esquema existente.
//   - Cursos asignados: course_preceptors.
//   - Retiros anticipados: early_departures (uno por registro de asistencia, o sea por día).
//   - Certificados médicos: tabla propia aam_medical_certificates (se crea al primer uso).

const sbCertificatesDDL = `
	CREATE TABLE IF NOT EXISTS aam_medical_certificates (
		id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
		student_id   UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
		start_date   DATE NOT NULL,
		end_date     DATE NOT NULL CHECK (end_date >= start_date),
		notes        TEXT NOT NULL DEFAULT '',
		file_name    TEXT NOT NULL DEFAULT '',
		content_type TEXT NOT NULL DEFAULT '',
		file_data    BYTEA,
		uploaded_by  UUID REFERENCES users(id) ON DELETE SET NULL,
		created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
	);
	CREATE INDEX IF NOT EXISTS idx_aam_certificates_student ON aam_medical_certificates(student_id);`

var (
	certTableMu    sync.Mutex
	certTableReady bool
)

// ensureCertificatesTable crea la tabla de certificados la primera vez que se usa.
func (p *SupabaseStore) ensureCertificatesTable(ctx context.Context) error {
	certTableMu.Lock()
	defer certTableMu.Unlock()
	if certTableReady {
		return nil
	}
	if _, err := p.pool.Exec(ctx, sbCertificatesDDL); err != nil {
		return err
	}
	certTableReady = true
	return nil
}

func (p *SupabaseStore) PreceptorCourseIDs(ctx context.Context, userID string) ([]string, error) {
	if !isUUID(userID) {
		return []string{}, nil
	}
	rows, err := p.pool.Query(ctx, `SELECT DISTINCT course_id::text FROM course_preceptors WHERE preceptor_id = $1::text::uuid`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]string, 0)
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out = append(out, id)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) CoursesWithClassesOn(ctx context.Context, courseIDs []string, weekday int) (map[string]bool, error) {
	out := map[string]bool{}
	if len(courseIDs) == 0 {
		return out, nil
	}
	rows, err := p.pool.Query(ctx, `
		SELECT c.id::text,
		       EXISTS(SELECT 1 FROM time_slots ts WHERE ts.course_id = c.id AND ts.is_active AND ts.day_of_week = $2),
		       EXISTS(SELECT 1 FROM time_slots ts WHERE ts.course_id = c.id AND ts.is_active)
		FROM courses c WHERE c.id = ANY($1::text[]::uuid[])`, courseIDs, weekday)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id string
		var today, any bool
		if err := rows.Scan(&id, &today, &any); err != nil {
			return nil, err
		}
		out[id] = today || (!any && weekday >= 1 && weekday <= 5)
	}
	return out, rows.Err()
}

// dayRows lista la situación de los alumnos del curso en la fecha (opcionalmente uno solo).
func (p *SupabaseStore) dayRows(ctx context.Context, courseID, date string, onlyStudent string) ([]domain.DayAttendanceRow, error) {
	query := `
		SELECT s.id::text, s.first_name, s.last_name, COALESCE(s.document_number, ''),
		       COALESCE('Taller ' || wg.group_label, ''),
		       EXISTS(SELECT 1 FROM nfc_bracelets b WHERE b.student_id = s.id AND b.is_active),
		       ar.id::text, COALESCE(ar.status::text, 'absent'),
		       CASE WHEN ar.id IS NULL THEN ''
		            WHEN ar.source = 'manual' AND ar.device_id IS NOT NULL THEN 'dni'
		            ELSE ar.source::text END,
		       ar.entry_timestamp,
		       (ar.id IS NOT NULL AND ar.device_id IS NOT NULL AND ar.registered_by IS NULL),
		       COALESCE(u.full_name, ''),
		       ed.departure_time
		FROM students s
		LEFT JOIN workshop_groups wg ON wg.id = s.workshop_group_id
		LEFT JOIN LATERAL (
			SELECT x.* FROM attendance_records x
			WHERE x.student_id = s.id AND (x.entry_timestamp AT TIME ZONE '` + sbTZ + `')::date = $2::date
			ORDER BY x.entry_timestamp ASC LIMIT 1
		) ar ON TRUE
		LEFT JOIN users u ON u.id = ar.registered_by
		LEFT JOIN early_departures ed ON ed.attendance_record_id = ar.id
		WHERE s.course_id = $1::text::uuid AND s.is_active`
	args := []any{courseID, date}
	if onlyStudent != "" {
		query += ` AND s.id = $3::text::uuid`
		args = append(args, onlyStudent)
	}
	query += ` ORDER BY s.last_name ASC, s.first_name ASC`

	rows, err := p.pool.Query(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.DayAttendanceRow, 0)
	for rows.Next() {
		var r domain.DayAttendanceRow
		if err := rows.Scan(&r.StudentID, &r.FirstName, &r.LastName, &r.DNI, &r.WorkshopGroupName, &r.HasBracelet,
			&r.RecordID, &r.Status, &r.Source, &r.EntryTimestamp, &r.Automatic, &r.ModifiedBy, &r.EarlyDepartureAt); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) DayAttendance(ctx context.Context, courseID, date string) (domain.DayAttendance, error) {
	if !isUUID(courseID) {
		return domain.DayAttendance{}, domain.NewError(404, "Curso no encontrado.")
	}
	d := domain.DayAttendance{CourseID: courseID, Date: date}
	err := p.pool.QueryRow(ctx, `SELECT `+sbCourseName+` FROM courses c WHERE c.id = $1::text::uuid`, courseID).Scan(&d.CourseName)
	if errors.Is(err, pgx.ErrNoRows) {
		return d, domain.NewError(404, "Curso no encontrado.")
	}
	if err != nil {
		return d, err
	}
	if d.Rows, err = p.dayRows(ctx, courseID, date, ""); err != nil {
		return d, err
	}
	d.Summarize()
	return d, nil
}

// manualTimestamp devuelve la hora a usar para un registro manual nuevo en la fecha dada:
// ahora si es hoy; si es otro día, el mediodía de ese día (para que quede en esa fecha).
func manualTimestamp(date string) (time.Time, error) {
	day, err := time.ParseInLocation("2006-01-02", date, domain.SchoolTZ)
	if err != nil {
		return time.Time{}, domain.NewError(400, "Fecha inválida (usar AAAA-MM-DD).")
	}
	now := time.Now().In(domain.SchoolTZ)
	if day.Year() == now.Year() && day.YearDay() == now.YearDay() {
		return now.UTC(), nil
	}
	return day.Add(12 * time.Hour).UTC(), nil
}

func (p *SupabaseStore) SetDayAttendance(ctx context.Context, studentID, date, status, userID string) (domain.DayAttendanceRow, error) {
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	ts, err := manualTimestamp(date)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	var userPtr *string
	if isUUID(userID) {
		userPtr = &userID
	}

	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := lockStudentDay(ctx, tx, st.ID, date); err != nil {
		return domain.DayAttendanceRow{}, err
	}
	recID, err := findDayRecord(ctx, tx, st.ID, date)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	if recID != "" {
		// Se conserva el origen (tótem/hora); registered_by marca la corrección manual.
		_, err = tx.Exec(ctx, `
			UPDATE attendance_records SET status = $2::text::attendance_status, registered_by = $3::text::uuid
			WHERE id = $1`, recID, status, userPtr)
	} else {
		slotID, _, _ := p.courseSlot(ctx, st.CourseID, isoWeekday(ts))
		_, err = tx.Exec(ctx, `
			INSERT INTO attendance_records (id, student_id, course_id, time_slot_id, registered_by, status, source, entry_timestamp)
			VALUES ($1, $2::text::uuid, $3::text::uuid, $4::text::uuid, $5::text::uuid, $6::text::attendance_status, 'manual', $7)`,
			domain.GenerateULID(ts), st.ID, st.CourseID, slotID, userPtr, status, ts)
	}
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.DayAttendanceRow{}, err
	}
	rows, err := p.dayRows(ctx, st.CourseID, date, st.ID)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	if len(rows) == 0 {
		return domain.DayAttendanceRow{}, domain.NewError(404, "Alumno no encontrado o inactivo.")
	}
	return rows[0], nil
}

func (p *SupabaseStore) StudentProfile(ctx context.Context, studentID string, statsFrom time.Time) (domain.StudentProfile, error) {
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.StudentProfile{}, err
	}
	prof := domain.StudentProfile{Student: *st}
	prof.Stats.FromDate = domain.AttendanceDateString(statsFrom)
	if err := p.ensureCertificatesTable(ctx); err != nil {
		return prof, err
	}
	err = p.pool.QueryRow(ctx, `
		SELECT TO_CHAR(s.birth_date, 'YYYY-MM-DD'), s.is_repeating_student,
		       (SELECT COUNT(*) FROM attendance_records ar WHERE ar.student_id = s.id AND ar.status = 'present' AND `+sbAttDate+` >= $2::date),
		       (SELECT COUNT(*) FROM attendance_records ar WHERE ar.student_id = s.id AND ar.status = 'late' AND `+sbAttDate+` >= $2::date),
		       (SELECT COUNT(*) FROM attendance_records ar WHERE ar.student_id = s.id
		          AND ar.status NOT IN ('present', 'late') AND `+sbAttDate+` >= $2::date),
		       (SELECT COUNT(*) FROM early_departures ed JOIN attendance_records ar ON ar.id = ed.attendance_record_id
		          WHERE ar.student_id = s.id),
		       (SELECT COUNT(*) FROM aam_medical_certificates mc WHERE mc.student_id = s.id)
		FROM students s WHERE s.id = $1::text::uuid`, studentID, prof.Stats.FromDate).
		Scan(&prof.BirthDate, &prof.IsRepeating, &prof.Stats.Present, &prof.Stats.Late, &prof.Stats.Absent,
			&prof.EarlyDepartures, &prof.Certificates)
	return prof, err
}

func (p *SupabaseStore) StudentAttendanceHistory(ctx context.Context, studentID string, from time.Time) ([]domain.AttendanceRecord, error) {
	if !isUUID(studentID) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	rows, err := p.pool.Query(ctx, sbRecordSelect+`
		WHERE ar.student_id = $1::text::uuid AND `+sbAttDate+` >= $2::date
		ORDER BY ar.entry_timestamp DESC`, studentID, domain.AttendanceDateString(from))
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

func (p *SupabaseStore) ListEarlyDepartures(ctx context.Context, studentID string) ([]domain.EarlyDeparture, error) {
	if !isUUID(studentID) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	rows, err := p.pool.Query(ctx, `
		SELECT ed.id::text, TO_CHAR(`+sbAttDate+`, 'YYYY-MM-DD'), ed.departure_time, ed.reason,
		       COALESCE(u.full_name, ''), ed.created_at
		FROM early_departures ed
		JOIN attendance_records ar ON ar.id = ed.attendance_record_id
		LEFT JOIN users u ON u.id = ed.registered_by
		WHERE ar.student_id = $1::text::uuid
		ORDER BY ed.departure_time DESC`, studentID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.EarlyDeparture, 0)
	for rows.Next() {
		var e domain.EarlyDeparture
		if err := rows.Scan(&e.ID, &e.Date, &e.DepartureTime, &e.Reason, &e.RegisteredBy, &e.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) CreateEarlyDeparture(ctx context.Context, studentID string, at time.Time, reason, userID string) (domain.EarlyDeparture, error) {
	st, err := p.GetStudentByID(ctx, studentID)
	if err != nil {
		return domain.EarlyDeparture{}, err
	}
	if !isUUID(userID) {
		return domain.EarlyDeparture{}, domain.NewError(400, "No se pudo identificar al preceptor.")
	}
	date := domain.AttendanceDateString(at)

	tx, err := p.pool.Begin(ctx)
	if err != nil {
		return domain.EarlyDeparture{}, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := lockStudentDay(ctx, tx, st.ID, date); err != nil {
		return domain.EarlyDeparture{}, err
	}
	var recID, status string
	var entry time.Time
	err = tx.QueryRow(ctx, `
		SELECT ar.id::text, ar.status::text, ar.entry_timestamp FROM attendance_records ar
		WHERE ar.student_id = $1::text::uuid AND `+sbAttDate+` = $2::date
		ORDER BY ar.entry_timestamp ASC LIMIT 1`, st.ID, date).Scan(&recID, &status, &entry)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && status != domain.StatusPresent && status != domain.StatusLate) {
		return domain.EarlyDeparture{}, domain.NewError(409,
			"El alumno no figura presente ese día. Marcá su asistencia antes de registrar el retiro.")
	}
	if err != nil {
		return domain.EarlyDeparture{}, err
	}
	if at.Before(entry.Truncate(time.Minute)) { // el retiro se carga al minuto
		return domain.EarlyDeparture{}, domain.Errorf(400, "La hora del retiro no puede ser anterior al ingreso (%s).",
			entry.In(domain.SchoolTZ).Format("15:04"))
	}
	var id string
	err = tx.QueryRow(ctx, `
		INSERT INTO early_departures (attendance_record_id, departure_time, reason, registered_by)
		VALUES ($1, $2, $3, $4::text::uuid) RETURNING id::text`, recID, at.UTC(), reason, userID).Scan(&id)
	if isUniqueViolation(err) {
		return domain.EarlyDeparture{}, domain.NewError(409, "El alumno ya tiene un retiro registrado ese día.")
	}
	if err != nil {
		return domain.EarlyDeparture{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.EarlyDeparture{}, err
	}
	list, err := p.ListEarlyDepartures(ctx, st.ID)
	if err != nil {
		return domain.EarlyDeparture{}, err
	}
	for _, e := range list {
		if e.ID == id {
			return e, nil
		}
	}
	return domain.EarlyDeparture{ID: id, Date: date, DepartureTime: at, Reason: reason}, nil
}

const sbCertSelect = `
	SELECT mc.id::text, mc.student_id::text, TO_CHAR(mc.start_date, 'YYYY-MM-DD'), TO_CHAR(mc.end_date, 'YYYY-MM-DD'),
	       mc.notes, mc.file_name, mc.content_type, mc.file_data IS NOT NULL, COALESCE(u.full_name, ''), mc.created_at
	FROM aam_medical_certificates mc
	LEFT JOIN users u ON u.id = mc.uploaded_by`

func scanCert(row pgx.Row) (domain.MedicalCertificate, error) {
	var c domain.MedicalCertificate
	err := row.Scan(&c.ID, &c.StudentID, &c.StartDate, &c.EndDate, &c.Notes, &c.FileName, &c.ContentType, &c.HasFile,
		&c.UploadedBy, &c.CreatedAt)
	return c, err
}

func (p *SupabaseStore) ListCertificates(ctx context.Context, studentID string) ([]domain.MedicalCertificate, error) {
	if !isUUID(studentID) {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	if err := p.ensureCertificatesTable(ctx); err != nil {
		return nil, err
	}
	rows, err := p.pool.Query(ctx, sbCertSelect+` WHERE mc.student_id = $1::text::uuid ORDER BY mc.start_date DESC, mc.created_at DESC`, studentID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.MedicalCertificate, 0)
	for rows.Next() {
		c, err := scanCert(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) CreateCertificate(ctx context.Context, in CreateCertificateInput) (domain.MedicalCertificate, error) {
	if _, err := p.GetStudentByID(ctx, in.StudentID); err != nil {
		return domain.MedicalCertificate{}, err
	}
	if err := p.ensureCertificatesTable(ctx); err != nil {
		return domain.MedicalCertificate{}, err
	}
	var data any
	if len(in.Data) > 0 {
		data = in.Data
	}
	var uploader *string
	if isUUID(in.UploadedBy) {
		uploader = &in.UploadedBy
	}
	var id string
	err := p.pool.QueryRow(ctx, `
		INSERT INTO aam_medical_certificates (student_id, start_date, end_date, notes, file_name, content_type, file_data, uploaded_by)
		VALUES ($1::text::uuid, $2::date, $3::date, $4, $5, $6, $7, $8::text::uuid) RETURNING id::text`,
		in.StudentID, in.StartDate, in.EndDate, in.Notes, in.FileName, in.ContentType, data, uploader).Scan(&id)
	if err != nil {
		return domain.MedicalCertificate{}, err
	}
	return scanCert(p.pool.QueryRow(ctx, sbCertSelect+` WHERE mc.id = $1::text::uuid`, id))
}

func (p *SupabaseStore) GetCertificateFile(ctx context.Context, certificateID string) (domain.CertificateFile, error) {
	if !isUUID(certificateID) {
		return domain.CertificateFile{}, domain.NewError(404, "Certificado no encontrado.")
	}
	if err := p.ensureCertificatesTable(ctx); err != nil {
		return domain.CertificateFile{}, err
	}
	var f domain.CertificateFile
	err := p.pool.QueryRow(ctx, `
		SELECT student_id::text, file_name, content_type, file_data FROM aam_medical_certificates WHERE id = $1::text::uuid`,
		certificateID).Scan(&f.StudentID, &f.FileName, &f.ContentType, &f.Data)
	if errors.Is(err, pgx.ErrNoRows) {
		return f, domain.NewError(404, "Certificado no encontrado.")
	}
	return f, err
}

var _ PreceptorStore = (*SupabaseStore)(nil)
