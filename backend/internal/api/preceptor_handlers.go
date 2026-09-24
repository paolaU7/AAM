package api

import (
	"encoding/base64"
	"fmt"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
	"github.com/go-chi/chi/v5"
)

// Panel de preceptores. Cada preceptor accede SOLO a sus cursos asignados y a los
// alumnos de esos cursos; se valida en cada request (no alcanza con ocultarlo en la UI).
// Las cuentas de dirección tienen acceso a todos los cursos.

func (s *Server) precStore(w http.ResponseWriter) (store.PreceptorStore, bool) {
	ps, ok := s.Store.(store.PreceptorStore)
	if !ok {
		writeErr(w, domain.NewError(501, "El panel de preceptores no está disponible con este almacenamiento."))
	}
	return ps, ok
}

// courseScope devuelve los cursos visibles para el usuario (all = dirección, ve todo).
func (s *Server) courseScope(r *http.Request, ps store.PreceptorStore) (ids []string, all bool, err error) {
	claims := userFromCtx(r)
	if claims == nil {
		return nil, false, domain.NewError(401, "Sesión requerida.")
	}
	if claims.Role == domain.RoleAdmin {
		return nil, true, nil
	}
	ids, err = ps.PreceptorCourseIDs(r.Context(), claims.UserID)
	return ids, false, err
}

func (s *Server) canAccessCourse(r *http.Request, ps store.PreceptorStore, courseID string) error {
	ids, all, err := s.courseScope(r, ps)
	if err != nil {
		return err
	}
	if all || slices.Contains(ids, courseID) {
		return nil
	}
	return domain.NewError(403, "No tenés asignado este curso.")
}

// studentInScope carga el alumno y verifica que pertenezca a un curso del preceptor.
func (s *Server) studentInScope(w http.ResponseWriter, r *http.Request) (store.PreceptorStore, *domain.Student, bool) {
	ps, ok := s.precStore(w)
	if !ok {
		return nil, nil, false
	}
	st, err := s.Store.GetStudentByID(r.Context(), chi.URLParam(r, "id"))
	if err != nil {
		writeErr(w, err)
		return nil, nil, false
	}
	if err := s.canAccessCourse(r, ps, st.CourseID); err != nil {
		writeErr(w, domain.NewError(403, "No tenés acceso a este alumno."))
		return nil, nil, false
	}
	return ps, st, true
}

func todayDate() string { return domain.AttendanceDateString(time.Now().UTC()) }

// parseDateParam valida una fecha AAAA-MM-DD que no sea futura (vacía = hoy).
func parseDateParam(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return todayDate(), nil
	}
	d, err := time.ParseInLocation("2006-01-02", raw, domain.SchoolTZ)
	if err != nil {
		return "", domain.NewError(400, "Fecha inválida (usar AAAA-MM-DD).")
	}
	if d.Format("2006-01-02") > todayDate() {
		return "", domain.NewError(400, "No se puede cargar asistencia de una fecha futura.")
	}
	return raw, nil
}

func isoWeekdayNow() int {
	wd := int(time.Now().In(domain.SchoolTZ).Weekday())
	if wd == 0 {
		return 7
	}
	return wd
}

// GET /api/preceptor/courses — cursos asignados, con la asistencia de hoy.
func (s *Server) handlePrecCourses(w http.ResponseWriter, r *http.Request) {
	ps, ok := s.precStore(w)
	if !ok {
		return
	}
	ids, all, err := s.courseScope(r, ps)
	if err != nil {
		writeErr(w, err)
		return
	}
	courses, err := s.Store.ListCourses(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	visible := make([]domain.Course, 0)
	visibleIDs := make([]string, 0)
	for _, c := range courses {
		if all || slices.Contains(ids, c.ID) {
			visible = append(visible, c)
			visibleIDs = append(visibleIDs, c.ID)
		}
	}
	classes, err := ps.CoursesWithClassesOn(r.Context(), visibleIDs, isoWeekdayNow())
	if err != nil {
		writeErr(w, err)
		return
	}
	date := todayDate()
	out := make([]domain.PreceptorCourse, 0, len(visible))
	for _, c := range visible {
		pc := domain.PreceptorCourse{Course: c, HasClassesToday: classes[c.ID]}
		if pc.HasClassesToday {
			day, err := ps.DayAttendance(r.Context(), c.ID, date)
			if err != nil {
				writeErr(w, err)
				return
			}
			pc.TodayPresent, pc.TodayLate, pc.TodayAbsent = day.Present, day.Late, day.Absent
		}
		out = append(out, pc)
	}
	writeJSON(w, http.StatusOK, map[string]any{"date": date, "courses": out})
}

// GET /api/preceptor/courses/{id}/attendance?date=AAAA-MM-DD
func (s *Server) handlePrecDayAttendance(w http.ResponseWriter, r *http.Request) {
	ps, ok := s.precStore(w)
	if !ok {
		return
	}
	courseID := chi.URLParam(r, "id")
	if err := s.canAccessCourse(r, ps, courseID); err != nil {
		writeErr(w, err)
		return
	}
	date, err := parseDateParam(r.URL.Query().Get("date"))
	if err != nil {
		writeErr(w, err)
		return
	}
	day, err := ps.DayAttendance(r.Context(), courseID, date)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, day)
}

// PUT /api/preceptor/courses/{id}/attendance/{studentId}  {"status": "...", "date": "AAAA-MM-DD"}
func (s *Server) handlePrecSetAttendance(w http.ResponseWriter, r *http.Request) {
	ps, ok := s.precStore(w)
	if !ok {
		return
	}
	courseID := chi.URLParam(r, "id")
	if err := s.canAccessCourse(r, ps, courseID); err != nil {
		writeErr(w, err)
		return
	}
	var body struct {
		Status string `json:"status"`
		Date   string `json:"date"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if !domain.IsValidAttendanceStatus(body.Status) {
		writeErr(w, domain.NewError(400, "Estado de asistencia inválido."))
		return
	}
	date, err := parseDateParam(body.Date)
	if err != nil {
		writeErr(w, err)
		return
	}
	st, err := s.Store.GetStudentByID(r.Context(), chi.URLParam(r, "studentId"))
	if err != nil {
		writeErr(w, err)
		return
	}
	if st.CourseID != courseID {
		writeErr(w, domain.NewError(403, "El alumno no pertenece a este curso."))
		return
	}
	row, err := ps.SetDayAttendance(r.Context(), st.ID, date, body.Status, userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, row)
}

// GET /api/preceptor/courses/{id}/students?q=texto
func (s *Server) handlePrecCourseStudents(w http.ResponseWriter, r *http.Request) {
	ps, ok := s.precStore(w)
	if !ok {
		return
	}
	courseID := chi.URLParam(r, "id")
	if err := s.canAccessCourse(r, ps, courseID); err != nil {
		writeErr(w, err)
		return
	}
	students, err := s.Store.ListStudents(r.Context(), courseID, r.URL.Query().Get("q"), false)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, students)
}

// GET /api/preceptor/students/{id} — ficha (estadísticas de los últimos 30 días).
func (s *Server) handlePrecStudentProfile(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	prof, err := ps.StudentProfile(r.Context(), st.ID, time.Now().AddDate(0, 0, -30))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, prof)
}

// GET /api/preceptor/students/{id}/attendance?days=60
func (s *Server) handlePrecStudentHistory(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	days := 60
	if v, err := strconv.Atoi(r.URL.Query().Get("days")); err == nil && v > 0 && v <= 366 {
		days = v
	}
	recs, err := ps.StudentAttendanceHistory(r.Context(), st.ID, time.Now().AddDate(0, 0, -days))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, recs)
}

// PUT /api/preceptor/students/{id}/bracelet  {"nfc_uid": "...", "force_reassign": bool}
func (s *Server) handlePrecAssignBracelet(w http.ResponseWriter, r *http.Request) {
	_, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	var body struct {
		NfcUID        string `json:"nfc_uid"`
		ForceReassign bool   `json:"force_reassign"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	uid, err := domain.NormalizeNFCUID(body.NfcUID)
	if err != nil {
		writeErr(w, err)
		return
	}
	updated, err := s.Store.AssignCard(r.Context(), st.ID, uid, userFromCtx(r).UserID, body.ForceReassign)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, updated)
}

// DELETE /api/preceptor/students/{id}/bracelet
func (s *Server) handlePrecUnlinkBracelet(w http.ResponseWriter, r *http.Request) {
	_, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	if err := s.Store.UnlinkCard(r.Context(), st.ID); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handlePrecListDepartures(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	list, err := ps.ListEarlyDepartures(r.Context(), st.ID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

// POST /api/preceptor/students/{id}/early-departures  {"time": "HH:MM", "date": "AAAA-MM-DD", "reason": "..."}
func (s *Server) handlePrecCreateDeparture(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	var body struct {
		Time   string `json:"time"`
		Date   string `json:"date"`
		Reason string `json:"reason"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	reason := strings.TrimSpace(body.Reason)
	if reason == "" {
		writeErr(w, domain.NewError(400, "Indicá el motivo del retiro."))
		return
	}
	date, err := parseDateParam(body.Date)
	if err != nil {
		writeErr(w, err)
		return
	}
	hhmm, err := domain.ValidateHHMM(body.Time)
	if err != nil {
		writeErr(w, err)
		return
	}
	at, err := time.ParseInLocation("2006-01-02 15:04", date+" "+hhmm, domain.SchoolTZ)
	if err != nil {
		writeErr(w, domain.NewError(400, "Hora inválida."))
		return
	}
	if at.After(time.Now().Add(5 * time.Minute)) {
		writeErr(w, domain.NewError(400, "La hora del retiro no puede ser futura."))
		return
	}
	ed, err := ps.CreateEarlyDeparture(r.Context(), st.ID, at, reason, userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, ed)
}

func (s *Server) handlePrecListCertificates(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	list, err := ps.ListCertificates(r.Context(), st.ID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

var allowedCertTypes = map[string]bool{"application/pdf": true, "image/jpeg": true, "image/png": true, "image/webp": true, "image/heic": true}

// POST /api/preceptor/students/{id}/certificates
// {"start_date","end_date","notes","file_name","content_type","file_base64"} (archivo opcional, máx. 5 MB)
func (s *Server) handlePrecCreateCertificate(w http.ResponseWriter, r *http.Request) {
	ps, st, ok := s.studentInScope(w, r)
	if !ok {
		return
	}
	var body struct {
		StartDate   string `json:"start_date"`
		EndDate     string `json:"end_date"`
		Notes       string `json:"notes"`
		FileName    string `json:"file_name"`
		ContentType string `json:"content_type"`
		FileBase64  string `json:"file_base64"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	start, err1 := time.Parse("2006-01-02", strings.TrimSpace(body.StartDate))
	end, err2 := time.Parse("2006-01-02", strings.TrimSpace(body.EndDate))
	if err1 != nil || err2 != nil {
		writeErr(w, domain.NewError(400, "Indicá las fechas de inicio y fin del certificado (AAAA-MM-DD)."))
		return
	}
	if end.Before(start) {
		writeErr(w, domain.NewError(400, "La fecha de fin no puede ser anterior a la de inicio."))
		return
	}
	in := store.CreateCertificateInput{
		StudentID:  st.ID,
		StartDate:  start.Format("2006-01-02"),
		EndDate:    end.Format("2006-01-02"),
		Notes:      strings.TrimSpace(body.Notes),
		UploadedBy: userFromCtx(r).UserID,
	}
	if body.FileBase64 != "" {
		data, err := base64.StdEncoding.DecodeString(body.FileBase64)
		if err != nil {
			writeErr(w, domain.NewError(400, "El archivo adjunto está dañado."))
			return
		}
		if len(data) > domain.MaxCertificateFileBytes {
			writeErr(w, domain.NewError(413, "El archivo supera el máximo de 5 MB."))
			return
		}
		ct := strings.ToLower(strings.TrimSpace(body.ContentType))
		if !allowedCertTypes[ct] {
			writeErr(w, domain.NewError(400, "Formato no permitido. Subí una foto (JPG, PNG) o un PDF."))
			return
		}
		in.Data, in.ContentType = data, ct
		in.FileName = strings.TrimSpace(body.FileName)
		if in.FileName == "" {
			in.FileName = "certificado"
		}
	}
	c, err := ps.CreateCertificate(r.Context(), in)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, c)
}

// GET /api/preceptor/certificates/{id}/file
func (s *Server) handlePrecCertificateFile(w http.ResponseWriter, r *http.Request) {
	ps, ok := s.precStore(w)
	if !ok {
		return
	}
	f, err := ps.GetCertificateFile(r.Context(), chi.URLParam(r, "id"))
	if err != nil {
		writeErr(w, err)
		return
	}
	st, err := s.Store.GetStudentByID(r.Context(), f.StudentID)
	if err != nil {
		writeErr(w, err)
		return
	}
	if err := s.canAccessCourse(r, ps, st.CourseID); err != nil {
		writeErr(w, domain.NewError(403, "No tenés acceso a este certificado."))
		return
	}
	if len(f.Data) == 0 {
		writeErr(w, domain.NewError(404, "Este certificado no tiene archivo adjunto."))
		return
	}
	w.Header().Set("Content-Type", f.ContentType)
	w.Header().Set("Content-Disposition", fmt.Sprintf("inline; filename=%q", f.FileName))
	w.Header().Set("Cache-Control", "private, no-store")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(f.Data)
}
