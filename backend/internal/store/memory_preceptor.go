package store

import (
	"context"
	"sort"
	"time"

	"github.com/aam/backend/internal/domain"
)

type memCertificate struct {
	domain.MedicalCertificate
	data []byte
}

func (m *MemoryStore) userNameLocked(id *string) string {
	if id == nil {
		return ""
	}
	return m.users[*id].FullName
}

func (m *MemoryStore) PreceptorCourseIDs(_ context.Context, userID string) ([]string, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return append([]string{}, m.preceptorCourses[userID]...), nil
}

// En memoria no hay horarios: los cursos tienen clases de lunes a viernes.
func (m *MemoryStore) CoursesWithClassesOn(_ context.Context, courseIDs []string, weekday int) (map[string]bool, error) {
	out := map[string]bool{}
	for _, id := range courseIDs {
		out[id] = weekday >= 1 && weekday <= 5
	}
	return out, nil
}

func (m *MemoryStore) dayRowLocked(st domain.Student, date string) domain.DayAttendanceRow {
	r := domain.DayAttendanceRow{StudentID: st.ID, FirstName: st.FirstName, LastName: st.LastName, DNI: st.DNI,
		WorkshopGroupName: st.WorkshopGroupName, HasBracelet: st.NfcUID != nil && *st.NfcUID != "", Status: domain.StatusAbsent}
	for _, rec := range m.attendance {
		if rec.StudentID == st.ID && rec.AttendanceDate == date {
			id, ts := rec.ID, rec.EntryTimestamp
			r.RecordID, r.Status, r.Source, r.EntryTimestamp = &id, rec.Status, rec.Source, &ts
			r.Automatic = rec.TotemID != nil && rec.RecordedBy == nil
			r.ModifiedBy = m.userNameLocked(rec.RecordedBy)
			if ed, ok := m.earlyDepartures[rec.ID]; ok {
				dt := ed.DepartureTime
				r.EarlyDepartureAt = &dt
			}
			break
		}
	}
	return r
}

func (m *MemoryStore) DayAttendance(_ context.Context, courseID, date string) (domain.DayAttendance, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	c, ok := m.courses[courseID]
	if !ok {
		return domain.DayAttendance{}, domain.NewError(404, "Curso no encontrado.")
	}
	d := domain.DayAttendance{CourseID: courseID, CourseName: c.Name, Date: date, Rows: []domain.DayAttendanceRow{}}
	for _, st := range m.students {
		if st.CourseID == courseID && st.IsActive {
			d.Rows = append(d.Rows, m.dayRowLocked(st, date))
		}
	}
	sort.Slice(d.Rows, func(i, j int) bool {
		return d.Rows[i].LastName+d.Rows[i].FirstName < d.Rows[j].LastName+d.Rows[j].FirstName
	})
	d.Summarize()
	return d, nil
}

func (m *MemoryStore) SetDayAttendance(_ context.Context, studentID, date, status, userID string) (domain.DayAttendanceRow, error) {
	ts, err := manualTimestamp(date)
	if err != nil {
		return domain.DayAttendanceRow{}, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[studentID]
	if !ok {
		return domain.DayAttendanceRow{}, domain.NewError(404, "Alumno no encontrado.")
	}
	uid := userID
	for id, rec := range m.attendance {
		if rec.StudentID == st.ID && rec.AttendanceDate == date {
			rec.Status, rec.RecordedBy = status, &uid
			m.attendance[id] = rec
			return m.dayRowLocked(st, date), nil
		}
	}
	rec := domain.AttendanceRecord{ID: domain.GenerateULID(ts), StudentID: st.ID, StudentName: st.FullName(), StudentDNI: st.DNI,
		CourseID: st.CourseID, CourseName: m.courses[st.CourseID].Name, TotemName: "Carga Manual", Status: status,
		Source: domain.SourceManual, EntryTimestamp: ts, AttendanceDate: date, RecordedBy: &uid, CreatedAt: time.Now().UTC()}
	m.attendance[rec.ID] = rec
	return m.dayRowLocked(st, date), nil
}

func (m *MemoryStore) StudentProfile(_ context.Context, studentID string, statsFrom time.Time) (domain.StudentProfile, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	st, ok := m.students[studentID]
	if !ok {
		return domain.StudentProfile{}, domain.NewError(404, "Alumno no encontrado.")
	}
	p := domain.StudentProfile{Student: st}
	p.Stats.FromDate = domain.AttendanceDateString(statsFrom)
	for _, rec := range m.attendance {
		if rec.StudentID != st.ID {
			continue
		}
		if _, ok := m.earlyDepartures[rec.ID]; ok {
			p.EarlyDepartures++
		}
		if rec.AttendanceDate < p.Stats.FromDate {
			continue
		}
		switch rec.Status {
		case domain.StatusPresent:
			p.Stats.Present++
		case domain.StatusLate:
			p.Stats.Late++
		default:
			p.Stats.Absent++
		}
	}
	for _, c := range m.certificates {
		if c.StudentID == st.ID {
			p.Certificates++
		}
	}
	return p, nil
}

func (m *MemoryStore) StudentAttendanceHistory(_ context.Context, studentID string, from time.Time) ([]domain.AttendanceRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	fromDate := domain.AttendanceDateString(from)
	out := make([]domain.AttendanceRecord, 0)
	for _, rec := range m.attendance {
		if rec.StudentID == studentID && rec.AttendanceDate >= fromDate {
			rec.RecordedByName = m.userNameLocked(rec.RecordedBy)
			out = append(out, rec)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].EntryTimestamp.After(out[j].EntryTimestamp) })
	return out, nil
}

func (m *MemoryStore) ListEarlyDepartures(_ context.Context, studentID string) ([]domain.EarlyDeparture, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]domain.EarlyDeparture, 0)
	for recID, ed := range m.earlyDepartures {
		if m.attendance[recID].StudentID == studentID {
			out = append(out, ed)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].DepartureTime.After(out[j].DepartureTime) })
	return out, nil
}

func (m *MemoryStore) CreateEarlyDeparture(_ context.Context, studentID string, at time.Time, reason, userID string) (domain.EarlyDeparture, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.students[studentID]; !ok {
		return domain.EarlyDeparture{}, domain.NewError(404, "Alumno no encontrado.")
	}
	date := domain.AttendanceDateString(at)
	for _, rec := range m.attendance {
		if rec.StudentID != studentID || rec.AttendanceDate != date {
			continue
		}
		if rec.Status != domain.StatusPresent && rec.Status != domain.StatusLate {
			break
		}
		if _, dup := m.earlyDepartures[rec.ID]; dup {
			return domain.EarlyDeparture{}, domain.NewError(409, "El alumno ya tiene un retiro registrado ese día.")
		}
		if at.Before(rec.EntryTimestamp.Truncate(time.Minute)) { // el retiro se carga al minuto
			return domain.EarlyDeparture{}, domain.Errorf(400, "La hora del retiro no puede ser anterior al ingreso (%s).",
				rec.EntryTimestamp.In(domain.SchoolTZ).Format("15:04"))
		}
		if m.earlyDepartures == nil {
			m.earlyDepartures = map[string]domain.EarlyDeparture{}
		}
		ed := domain.EarlyDeparture{ID: domain.GenerateUUID(), Date: date, DepartureTime: at.UTC(), Reason: reason,
			RegisteredBy: m.users[userID].FullName, CreatedAt: time.Now().UTC()}
		m.earlyDepartures[rec.ID] = ed
		return ed, nil
	}
	return domain.EarlyDeparture{}, domain.NewError(409,
		"El alumno no figura presente ese día. Marcá su asistencia antes de registrar el retiro.")
}

func (m *MemoryStore) ListCertificates(_ context.Context, studentID string) ([]domain.MedicalCertificate, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]domain.MedicalCertificate, 0)
	for _, c := range m.certificates {
		if c.StudentID == studentID {
			out = append(out, c.MedicalCertificate)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].StartDate > out[j].StartDate })
	return out, nil
}

func (m *MemoryStore) CreateCertificate(_ context.Context, in CreateCertificateInput) (domain.MedicalCertificate, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.students[in.StudentID]; !ok {
		return domain.MedicalCertificate{}, domain.NewError(404, "Alumno no encontrado.")
	}
	if m.certificates == nil {
		m.certificates = map[string]memCertificate{}
	}
	c := domain.MedicalCertificate{ID: domain.GenerateUUID(), StudentID: in.StudentID, StartDate: in.StartDate, EndDate: in.EndDate,
		Notes: in.Notes, FileName: in.FileName, ContentType: in.ContentType, HasFile: len(in.Data) > 0,
		UploadedBy: m.users[in.UploadedBy].FullName, CreatedAt: time.Now().UTC()}
	m.certificates[c.ID] = memCertificate{MedicalCertificate: c, data: in.Data}
	return c, nil
}

func (m *MemoryStore) GetCertificateFile(_ context.Context, certificateID string) (domain.CertificateFile, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	c, ok := m.certificates[certificateID]
	if !ok {
		return domain.CertificateFile{}, domain.NewError(404, "Certificado no encontrado.")
	}
	return domain.CertificateFile{StudentID: c.StudentID, FileName: c.FileName, ContentType: c.ContentType, Data: c.data}, nil
}

var _ PreceptorStore = (*MemoryStore)(nil)
