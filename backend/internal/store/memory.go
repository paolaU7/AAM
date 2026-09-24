package store

import (
	"context"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/aam/backend/internal/domain"
)

// MemoryStore implements Repository in memory for automated tests and local no-DB runs.
type MemoryStore struct {
	mu         sync.RWMutex
	users      map[string]domain.User
	config     domain.SchoolConfig
	courses    map[string]domain.Course
	students   map[string]domain.Student
	cardsByUID map[string]domain.NFCCard
	totems     map[string]domain.Totem
	attendance map[string]domain.AttendanceRecord
	// preceptorCourses: id de preceptor -> ids de cursos asignados.
	preceptorCourses map[string][]string
	workshopGroups   map[string]domain.WorkshopGroup
	// Panel de preceptores: retiros por id de registro de asistencia y certificados.
	earlyDepartures map[string]domain.EarlyDeparture
	certificates    map[string]memCertificate
	seeded          bool
}

func NewMemoryStore() *MemoryStore {
	return &MemoryStore{
		users:            make(map[string]domain.User),
		courses:          make(map[string]domain.Course),
		students:         make(map[string]domain.Student),
		cardsByUID:       make(map[string]domain.NFCCard),
		totems:           make(map[string]domain.Totem),
		attendance:       make(map[string]domain.AttendanceRecord),
		preceptorCourses: make(map[string][]string),
		workshopGroups:   make(map[string]domain.WorkshopGroup),
		config: domain.SchoolConfig{
			InstitutionName:       "Escuela Técnica AAM",
			DefaultStartTime:      "07:30",
			LateToleranceMinutes:  15,
			AbsentAfterMinutes:    60,
			PairingTimeoutSeconds: 600,
			UpdatedAt:             time.Now().UTC(),
		},
	}
}

func (m *MemoryStore) Migrate(context.Context) error {
	return nil
}

func (m *MemoryStore) SeedDemo(context.Context) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.seeded {
		return nil
	}
	now := time.Now().UTC()

	for _, u := range demoUsers {
		m.users[u.ID] = domain.User{
			ID:           u.ID,
			Email:        u.Email,
			PasswordHash: hashPassword(u.Password),
			FullName:     u.FullName,
			Role:         u.Role,
			IsActive:     true,
			CreatedAt:    now,
		}
	}

	for _, c := range demoCourses {
		m.courses[c.ID] = domain.Course{
			ID:                   c.ID,
			Name:                 c.Name,
			Shift:                c.Shift,
			YearLevel:            c.YearLevel,
			Division:             c.Division,
			StartTime:            c.StartTime,
			LateToleranceMinutes: c.TolMin,
			IsActive:             true,
			CreatedAt:            now,
		}
	}

	for _, s := range demoStudents {
		course := m.courses[s.CourseID]
		var uidPtr *string
		if s.CardUID != "" {
			u := s.CardUID
			uidPtr = &u
			m.cardsByUID[u] = domain.NFCCard{
				ID:          domain.GenerateUUID(),
				NfcUID:      u,
				StudentID:   s.ID,
				StudentName: s.FirstName + " " + s.LastName,
				StudentDNI:  s.DNI,
				CourseName:  course.Name,
				AssignedBy:  demoUsers[0].ID,
				AssignedAt:  now,
			}
		}
		m.students[s.ID] = domain.Student{
			ID:         s.ID,
			FirstName:  s.FirstName,
			LastName:   s.LastName,
			DNI:        s.DNI,
			CourseID:   s.CourseID,
			CourseName: course.Name,
			NfcUID:     uidPtr,
			IsActive:   true,
			CreatedAt:  now,
		}
	}

	for _, t := range demoTotems {
		m.totems[t.ID] = domain.Totem{
			ID:           t.ID,
			Name:         t.Name,
			Location:     t.Location,
			APIKeyHash:   domain.HashAPIKey(t.RawKey),
			APIKeyPrefix: t.RawKey[:12],
			IsRevoked:    false,
			Mode:         "attendance",
			CreatedAt:    now,
		}
	}

	localNow := now.In(domain.SchoolTZ)
	todayBase := time.Date(localNow.Year(), localNow.Month(), localNow.Day(), 7, 30, 0, 0, domain.SchoolTZ)
	for _, sample := range seedSampleDates(now) {
		st := m.students[sample.StudentID]
		course := m.courses[st.CourseID]
		totem := m.totems[sample.TotemID]
		tid := totem.ID
		ts := todayBase.Add(time.Duration(sample.Minutes) * time.Minute).UTC()
		recID := domain.GenerateULID(ts)
		m.attendance[recID] = domain.AttendanceRecord{
			ID:             recID,
			StudentID:      st.ID,
			StudentName:    st.FullName(),
			StudentDNI:     st.DNI,
			CourseID:       st.CourseID,
			CourseName:     course.Name,
			TotemID:        &tid,
			TotemName:      totem.Name,
			Status:         sample.Status,
			Source:         sample.Source,
			EntryTimestamp: ts,
			AttendanceDate: domain.AttendanceDateString(ts),
			CreatedAt:      ts,
		}
	}

	m.seeded = true
	return nil
}

func (m *MemoryStore) GetUserByEmail(_ context.Context, email string) (*domain.User, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	target := strings.ToLower(strings.TrimSpace(email))
	for _, u := range m.users {
		if strings.ToLower(u.Email) == target {
			cp := u
			return &cp, nil
		}
	}
	return nil, domain.NewError(404, "Usuario no encontrado.")
}

func (m *MemoryStore) GetUserByID(_ context.Context, id string) (*domain.User, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	u, ok := m.users[id]
	if !ok {
		return nil, domain.NewError(404, "Usuario no encontrado.")
	}
	cp := u
	return &cp, nil
}

func (m *MemoryStore) GetSchoolConfig(context.Context) (domain.SchoolConfig, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return m.config, nil
}

func (m *MemoryStore) UpdateSchoolConfig(_ context.Context, cfg domain.SchoolConfig) (domain.SchoolConfig, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	cfg.UpdatedAt = time.Now().UTC()
	m.config = cfg
	return m.config, nil
}

func (m *MemoryStore) ListCourses(context.Context) ([]domain.Course, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	counts := map[string]int{}
	paired := map[string]int{}
	for _, st := range m.students {
		if !st.IsActive {
			continue
		}
		counts[st.CourseID]++
		if st.NfcUID != nil && *st.NfcUID != "" {
			paired[st.CourseID]++
		}
	}
	groups := map[string]int{}
	for _, g := range m.workshopGroups {
		groups[g.CourseID]++
	}
	out := make([]domain.Course, 0, len(m.courses))
	for _, c := range m.courses {
		cp := c
		cp.StudentCount = counts[c.ID]
		cp.PairedCount = paired[c.ID]
		cp.WorkshopGroupCount = groups[c.ID]
		out = append(out, cp)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].YearLevel != out[j].YearLevel {
			return out[i].YearLevel < out[j].YearLevel
		}
		return out[i].Name < out[j].Name
	})
	return out, nil
}

func (m *MemoryStore) CreateCourse(_ context.Context, in CreateCourseInput) (domain.Course, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, c := range m.courses {
		if strings.EqualFold(c.Name, in.Name) {
			return domain.Course{}, domain.Errorf(409, "Ya existe el curso %s.", in.Name)
		}
	}
	c := domain.Course{
		ID:                   domain.GenerateUUID(),
		Name:                 in.Name,
		Shift:                in.Shift,
		YearLevel:            in.YearLevel,
		Division:             in.Division,
		StartTime:            in.StartTime,
		LateToleranceMinutes: in.LateToleranceMinutes,
		IsActive:             true,
		CreatedAt:            time.Now().UTC(),
	}
	m.courses[c.ID] = c
	return c, nil
}

func (m *MemoryStore) DeleteCourse(_ context.Context, id string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.courses[id]; !ok {
		return domain.NewError(404, "Curso no encontrado.")
	}
	for _, st := range m.students {
		if st.CourseID == id {
			return domain.NewError(409, "No se puede eliminar un curso que tiene alumnos asignados.")
		}
	}
	delete(m.courses, id)
	for gid, g := range m.workshopGroups {
		if g.CourseID == id {
			delete(m.workshopGroups, gid)
		}
	}
	for pid, list := range m.preceptorCourses {
		kept := list[:0]
		for _, c := range list {
			if c != id {
				kept = append(kept, c)
			}
		}
		m.preceptorCourses[pid] = kept
	}
	return nil
}

func (m *MemoryStore) ListStudents(_ context.Context, courseID, search string, onlyUnpaired bool) ([]domain.Student, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	q := strings.ToLower(strings.TrimSpace(search))
	out := make([]domain.Student, 0, len(m.students))
	for _, st := range m.students {
		if courseID != "" && st.CourseID != courseID {
			continue
		}
		if onlyUnpaired && st.NfcUID != nil && *st.NfcUID != "" {
			continue
		}
		if q != "" {
			full := strings.ToLower(st.FullName() + " " + st.DNI + " " + st.CourseName)
			if st.NfcUID != nil {
				full += " " + strings.ToLower(*st.NfcUID)
			}
			if !strings.Contains(full, q) {
				continue
			}
		}
		cp := st
		cp.CourseName = m.courses[st.CourseID].Name
		out = append(out, cp)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].LastName != out[j].LastName {
			return out[i].LastName < out[j].LastName
		}
		return out[i].FirstName < out[j].FirstName
	})
	return out, nil
}

func (m *MemoryStore) GetStudentByID(_ context.Context, id string) (*domain.Student, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	st, ok := m.students[id]
	if !ok {
		return nil, domain.NewError(404, "Alumno no encontrado.")
	}
	cp := st
	cp.CourseName = m.courses[st.CourseID].Name
	return &cp, nil
}

func (m *MemoryStore) CreateStudent(_ context.Context, in CreateStudentInput) (domain.Student, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	course, ok := m.courses[in.CourseID]
	if !ok {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	for _, st := range m.students {
		if st.DNI == in.DNI {
			return domain.Student{}, domain.NewError(409, "Ya existe un alumno registrado con ese DNI.")
		}
	}
	st := domain.Student{
		ID:         domain.GenerateUUID(),
		FirstName:  in.FirstName,
		LastName:   in.LastName,
		DNI:        in.DNI,
		CourseID:   in.CourseID,
		CourseName: course.Name,
		IsActive:   true,
		CreatedAt:  time.Now().UTC(),
	}
	m.students[st.ID] = st
	return st, nil
}

func (m *MemoryStore) UpdateStudent(_ context.Context, id string, in UpdateStudentInput) (domain.Student, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[id]
	if !ok {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	course, ok := m.courses[in.CourseID]
	if !ok {
		return domain.Student{}, domain.NewError(400, "El curso seleccionado no existe.")
	}
	for _, other := range m.students {
		if other.ID != id && other.DNI == in.DNI {
			return domain.Student{}, domain.NewError(409, "Otro alumno ya posee ese DNI.")
		}
	}
	if st.CourseID != in.CourseID {
		// El taller pertenece al curso: al cambiar de curso el alumno queda sin taller.
		st.WorkshopGroupID, st.WorkshopGroupName = nil, ""
	}
	st.FirstName = in.FirstName
	st.LastName = in.LastName
	st.DNI = in.DNI
	st.CourseID = in.CourseID
	st.CourseName = course.Name
	st.IsActive = in.IsActive
	m.students[id] = st
	return st, nil
}

func (m *MemoryStore) DeleteStudent(_ context.Context, id string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[id]
	if !ok {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	if st.NfcUID != nil {
		delete(m.cardsByUID, *st.NfcUID)
	}
	delete(m.students, id)
	return nil
}

func (m *MemoryStore) FindCardOwner(_ context.Context, uid string) (*domain.CardOwner, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	card, ok := m.cardsByUID[uid]
	if !ok {
		return nil, nil
	}
	st, ok := m.students[card.StudentID]
	if !ok {
		return nil, nil
	}
	return &domain.CardOwner{
		StudentID:   st.ID,
		StudentName: st.FullName(),
		DNI:         st.DNI,
		CourseName:  m.courses[st.CourseID].Name,
	}, nil
}

func (m *MemoryStore) AssignCard(_ context.Context, studentID, uid, assignedBy string, forceReassign bool) (domain.Student, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[studentID]
	if !ok {
		return domain.Student{}, domain.NewError(404, "Alumno no encontrado.")
	}
	if existing, taken := m.cardsByUID[uid]; taken && existing.StudentID != studentID {
		if !forceReassign {
			owner := m.students[existing.StudentID]
			return domain.Student{}, domain.Errorf(409, "La pulsera %s ya pertenece a %s (DNI %s).", uid, owner.FullName(), owner.DNI)
		}
		if prevOwner, ok := m.students[existing.StudentID]; ok {
			prevOwner.NfcUID = nil
			m.students[prevOwner.ID] = prevOwner
		}
		delete(m.cardsByUID, uid)
	}
	if st.NfcUID != nil && *st.NfcUID != uid {
		delete(m.cardsByUID, *st.NfcUID)
	}
	u := uid
	st.NfcUID = &u
	st.CourseName = m.courses[st.CourseID].Name
	m.students[studentID] = st
	m.cardsByUID[uid] = domain.NFCCard{
		ID:          domain.GenerateUUID(),
		NfcUID:      uid,
		StudentID:   st.ID,
		StudentName: st.FullName(),
		StudentDNI:  st.DNI,
		CourseName:  st.CourseName,
		AssignedBy:  assignedBy,
		AssignedAt:  time.Now().UTC(),
	}
	return st, nil
}

func (m *MemoryStore) UnlinkCard(_ context.Context, studentID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[studentID]
	if !ok {
		return domain.NewError(404, "Alumno no encontrado.")
	}
	if st.NfcUID != nil {
		delete(m.cardsByUID, *st.NfcUID)
		st.NfcUID = nil
		m.students[studentID] = st
	}
	return nil
}

func (m *MemoryStore) ListCards(context.Context) ([]domain.NFCCard, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]domain.NFCCard, 0, len(m.cardsByUID))
	for _, c := range m.cardsByUID {
		out = append(out, c)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].AssignedAt.After(out[j].AssignedAt)
	})
	return out, nil
}

func (m *MemoryStore) ListTotems(context.Context) ([]domain.Totem, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	today := domain.AttendanceDateString(time.Now().UTC())
	scans := map[string]int{}
	for _, rec := range m.attendance {
		if rec.AttendanceDate == today && rec.TotemID != nil {
			scans[*rec.TotemID]++
		}
	}
	out := make([]domain.Totem, 0, len(m.totems))
	for _, t := range m.totems {
		cp := t
		cp.TodayScans = scans[t.ID]
		out = append(out, cp)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].CreatedAt.Before(out[j].CreatedAt)
	})
	return out, nil
}

func (m *MemoryStore) GetTotemByID(_ context.Context, id string) (*domain.Totem, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	t, ok := m.totems[id]
	if !ok {
		return nil, domain.NewError(404, "Tótem no encontrado.")
	}
	cp := t
	return &cp, nil
}

func (m *MemoryStore) GetTotemByAPIKey(_ context.Context, rawKey string) (*domain.Totem, error) {
	hash := domain.HashAPIKey(rawKey)
	m.mu.RLock()
	defer m.mu.RUnlock()
	for _, t := range m.totems {
		if t.APIKeyHash == hash {
			cp := t
			return &cp, nil
		}
	}
	return nil, domain.NewError(401, "API key de tótem inválida.")
}

func (m *MemoryStore) CreateTotem(_ context.Context, name, location string) (domain.CreatedTotem, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	raw, prefix, hash := domain.GenerateAPIKey()
	t := domain.Totem{
		ID:           domain.GenerateUUID(),
		Name:         name,
		Location:     location,
		APIKeyHash:   hash,
		APIKeyPrefix: prefix,
		IsRevoked:    false,
		Mode:         "attendance",
		CreatedAt:    time.Now().UTC(),
	}
	m.totems[t.ID] = t
	return domain.CreatedTotem{Totem: t, APIKey: raw}, nil
}

func (m *MemoryStore) UpdateTotem(_ context.Context, id, name, location string) (domain.Totem, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	t, ok := m.totems[id]
	if !ok {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	t.Name = name
	t.Location = location
	m.totems[id] = t
	return t, nil
}

func (m *MemoryStore) SetTotemRevoked(_ context.Context, id string, revoked bool) (domain.Totem, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	t, ok := m.totems[id]
	if !ok {
		return domain.Totem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	t.IsRevoked = revoked
	m.totems[id] = t
	return t, nil
}

func (m *MemoryStore) RotateTotemKey(_ context.Context, id string) (domain.CreatedTotem, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	t, ok := m.totems[id]
	if !ok {
		return domain.CreatedTotem{}, domain.NewError(404, "Tótem no encontrado.")
	}
	raw, prefix, hash := domain.GenerateAPIKey()
	t.APIKeyHash = hash
	t.APIKeyPrefix = prefix
	t.IsRevoked = false
	m.totems[id] = t
	return domain.CreatedTotem{Totem: t, APIKey: raw}, nil
}

func (m *MemoryStore) TouchTotem(_ context.Context, id string, seenAt time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	t, ok := m.totems[id]
	if !ok {
		return nil
	}
	ts := seenAt.UTC()
	t.LastSeenAt = &ts
	m.totems[id] = t
	return nil
}

func (m *MemoryStore) IngestDeviceReading(_ context.Context, in domain.DeviceReadingInput) (domain.DeviceIngestResult, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if existing, ok := m.attendance[in.ID]; ok {
		return domain.DeviceIngestResult{
			ID:                existing.ID,
			Stored:            false,
			AlreadyRegistered: true,
			Status:            existing.Status,
			StudentName:       existing.StudentName,
			Record:            &existing,
		}, nil
	}

	var student *domain.Student
	source := domain.SourceNFC
	if in.TagUID != "" {
		if card, ok := m.cardsByUID[in.TagUID]; ok {
			if st, found := m.students[card.StudentID]; found {
				cp := st
				student = &cp
			}
		}
	} else if in.DNI != "" {
		source = domain.SourceDNI
		for _, st := range m.students {
			if st.DNI == in.DNI {
				cp := st
				student = &cp
				break
			}
		}
	}

	if student == nil {
		if in.TagUID != "" {
			return domain.DeviceIngestResult{}, domain.NewError(422, "Pulsera NFC no vinculada a ningún alumno.")
		}
		return domain.DeviceIngestResult{}, domain.NewError(422, "DNI no encontrado en el padrón de alumnos.")
	}
	if !student.IsActive {
		return domain.DeviceIngestResult{}, domain.NewError(422, "El alumno se encuentra inactivo.")
	}

	attDate := domain.AttendanceDateString(in.EntryTimestamp)
	for _, rec := range m.attendance {
		if rec.StudentID == student.ID && rec.AttendanceDate == attDate {
			cp := rec
			return domain.DeviceIngestResult{
				ID:                rec.ID,
				Stored:            false,
				AlreadyRegistered: true,
				Status:            rec.Status,
				StudentName:       student.FullName(),
				Record:            &cp,
			}, nil
		}
	}

	course := m.courses[student.CourseID]
	startTime := course.StartTime
	if startTime == "" {
		startTime = m.config.DefaultStartTime
	}
	tol := course.LateToleranceMinutes
	if tol <= 0 {
		tol = m.config.LateToleranceMinutes
	}
	status := domain.ComputeAttendanceStatus(in.EntryTimestamp, startTime, tol, m.config.AbsentAfterMinutes)

	totemName := "Tótem"
	var totemID *string
	if in.TotemID != "" {
		tid := in.TotemID
		totemID = &tid
		if t, ok := m.totems[tid]; ok {
			totemName = t.Name
		}
	}

	rec := domain.AttendanceRecord{
		ID:             in.ID,
		StudentID:      student.ID,
		StudentName:    student.FullName(),
		StudentDNI:     student.DNI,
		CourseID:       student.CourseID,
		CourseName:     course.Name,
		TotemID:        totemID,
		TotemName:      totemName,
		Status:         status,
		Source:         source,
		EntryTimestamp: in.EntryTimestamp.UTC(),
		AttendanceDate: attDate,
		CreatedAt:      time.Now().UTC(),
	}
	m.attendance[rec.ID] = rec
	cp := rec
	return domain.DeviceIngestResult{
		ID:                rec.ID,
		Stored:            true,
		AlreadyRegistered: false,
		Status:            rec.Status,
		StudentName:       rec.StudentName,
		Record:            &cp,
	}, nil
}

func (m *MemoryStore) ListAttendance(_ context.Context, filter AttendanceFilter) ([]domain.AttendanceRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	q := strings.ToLower(strings.TrimSpace(filter.Search))
	out := make([]domain.AttendanceRecord, 0)
	for _, rec := range m.attendance {
		if filter.Date != "" && rec.AttendanceDate != filter.Date {
			continue
		}
		if filter.CourseID != "" && rec.CourseID != filter.CourseID {
			continue
		}
		if filter.TotemID != "" && (rec.TotemID == nil || *rec.TotemID != filter.TotemID) {
			continue
		}
		if filter.Status != "" && rec.Status != filter.Status {
			continue
		}
		if filter.Source != "" && rec.Source != filter.Source {
			continue
		}
		if q != "" {
			haystack := strings.ToLower(rec.StudentName + " " + rec.StudentDNI + " " + rec.CourseName)
			if !strings.Contains(haystack, q) {
				continue
			}
		}
		out = append(out, rec)
	}
	sort.Slice(out, func(i, j int) bool {
		return out[i].EntryTimestamp.After(out[j].EntryTimestamp)
	})
	return out, nil
}

func (m *MemoryStore) RecordManualAttendance(_ context.Context, in ManualAttendanceInput) (domain.AttendanceRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	st, ok := m.students[in.StudentID]
	if !ok {
		return domain.AttendanceRecord{}, domain.NewError(404, "Alumno no encontrado.")
	}
	course := m.courses[st.CourseID]
	attDate := domain.AttendanceDateString(in.EntryTimestamp)
	for id, rec := range m.attendance {
		if rec.StudentID == st.ID && rec.AttendanceDate == attDate {
			rec.Status = in.Status
			rec.Source = domain.SourceManual
			rec.Note = in.Note
			rec.EntryTimestamp = in.EntryTimestamp.UTC()
			recBy := in.RecordedBy
			rec.RecordedBy = &recBy
			m.attendance[id] = rec
			return rec, nil
		}
	}
	recBy := in.RecordedBy
	rec := domain.AttendanceRecord{
		ID:             domain.GenerateULID(in.EntryTimestamp),
		StudentID:      st.ID,
		StudentName:    st.FullName(),
		StudentDNI:     st.DNI,
		CourseID:       st.CourseID,
		CourseName:     course.Name,
		TotemName:      "Carga Manual",
		Status:         in.Status,
		Source:         domain.SourceManual,
		EntryTimestamp: in.EntryTimestamp.UTC(),
		AttendanceDate: attDate,
		Note:           in.Note,
		RecordedBy:     &recBy,
		CreatedAt:      time.Now().UTC(),
	}
	m.attendance[rec.ID] = rec
	return rec, nil
}

func (m *MemoryStore) UpdateAttendanceStatus(_ context.Context, id, status, note string) (domain.AttendanceRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.attendance[id]
	if !ok {
		return domain.AttendanceRecord{}, domain.NewError(404, "Registro de asistencia no encontrado.")
	}
	rec.Status = status
	if note != "" {
		rec.Note = note
	}
	m.attendance[id] = rec
	return rec, nil
}

func (m *MemoryStore) GetDashboardSummary(_ context.Context, dateStr string) (domain.DashboardSummary, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	if dateStr == "" {
		dateStr = domain.AttendanceDateString(time.Now().UTC())
	}

	courseStats := map[string]*domain.CourseAttendanceStat{}
	for _, c := range m.courses {
		courseStats[c.ID] = &domain.CourseAttendanceStat{
			CourseID:   c.ID,
			CourseName: c.Name,
		}
	}

	totalStudents := 0
	pairedStudents := 0
	for _, st := range m.students {
		if !st.IsActive {
			continue
		}
		totalStudents++
		if st.NfcUID != nil && *st.NfcUID != "" {
			pairedStudents++
		}
		if cs, ok := courseStats[st.CourseID]; ok {
			cs.Total++
		}
	}

	presentCount := 0
	lateCount := 0
	absentCount := 0
	recent := make([]domain.AttendanceRecord, 0)
	for _, rec := range m.attendance {
		if rec.AttendanceDate != dateStr {
			continue
		}
		recent = append(recent, rec)
		cs := courseStats[rec.CourseID]
		switch rec.Status {
		case domain.StatusPresent:
			presentCount++
			if cs != nil {
				cs.Present++
			}
		case domain.StatusLate:
			lateCount++
			if cs != nil {
				cs.Late++
			}
		case domain.StatusAbsent, domain.StatusAbsentWithPresence:
			absentCount++
			if cs != nil {
				cs.Absent++
			}
		}
	}

	sort.Slice(recent, func(i, j int) bool {
		return recent[i].EntryTimestamp.After(recent[j].EntryTimestamp)
	})
	if len(recent) > 12 {
		recent = recent[:12]
	}

	breakdown := make([]domain.CourseAttendanceStat, 0, len(courseStats))
	for _, cs := range courseStats {
		breakdown = append(breakdown, *cs)
	}
	sort.Slice(breakdown, func(i, j int) bool {
		return breakdown[i].CourseName < breakdown[j].CourseName
	})

	return domain.DashboardSummary{
		Date:            dateStr,
		TotalStudents:   totalStudents,
		PairedStudents:  pairedStudents,
		PresentCount:    presentCount,
		LateCount:       lateCount,
		AbsentCount:     absentCount,
		TotalTotems:     len(m.totems),
		CourseBreakdown: breakdown,
		RecentRecords:   recent,
	}, nil
}
