package api

import (
	"net/http"
	"strings"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
	"github.com/go-chi/chi/v5"
)

func (s *Server) handleListCourses(w http.ResponseWriter, r *http.Request) {
	courses, err := s.Store.ListCourses(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, courses)
}

func (s *Server) handleCreateCourse(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Name                 string `json:"name"`
		Shift                string `json:"shift"`
		YearLevel            int    `json:"year_level"`
		Division             string `json:"division"`
		StartTime            string `json:"start_time"`
		LateToleranceMinutes int    `json:"late_tolerance_minutes"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	name := strings.TrimSpace(body.Name)
	if name == "" {
		writeErr(w, domain.NewError(400, "El nombre del curso es obligatorio."))
		return
	}
	startTime, err := domain.ValidateHHMM(body.StartTime)
	if err != nil {
		writeErr(w, err)
		return
	}
	shift := strings.TrimSpace(body.Shift)
	if shift == "" {
		shift = "morning"
	}
	if body.YearLevel <= 0 {
		body.YearLevel = 1
	}
	if body.LateToleranceMinutes < 0 {
		body.LateToleranceMinutes = 15
	}
	div := strings.TrimSpace(body.Division)
	if div == "" {
		div = "1"
	}
	course, err := s.Store.CreateCourse(r.Context(), store.CreateCourseInput{
		Name:                 name,
		Shift:                shift,
		YearLevel:            body.YearLevel,
		Division:             div,
		StartTime:            startTime,
		LateToleranceMinutes: body.LateToleranceMinutes,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, course)
}

func (s *Server) handleDeleteCourse(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if err := s.Store.DeleteCourse(r.Context(), id); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleListStudents(w http.ResponseWriter, r *http.Request) {
	courseID := strings.TrimSpace(r.URL.Query().Get("course_id"))
	search := strings.TrimSpace(r.URL.Query().Get("q"))
	onlyUnpaired := strings.EqualFold(r.URL.Query().Get("unpaired"), "true")
	students, err := s.Store.ListStudents(r.Context(), courseID, search, onlyUnpaired)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, students)
}

func (s *Server) handleCreateStudent(w http.ResponseWriter, r *http.Request) {
	var body struct {
		FirstName string `json:"first_name"`
		LastName  string `json:"last_name"`
		DNI       string `json:"dni"`
		CourseID  string `json:"course_id"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	first := strings.TrimSpace(body.FirstName)
	last := strings.TrimSpace(body.LastName)
	if first == "" || last == "" || strings.TrimSpace(body.CourseID) == "" {
		writeErr(w, domain.NewError(400, "Nombre, apellido y curso son obligatorios."))
		return
	}
	dni, err := domain.NormalizeDNI(body.DNI)
	if err != nil {
		writeErr(w, err)
		return
	}
	st, err := s.Store.CreateStudent(r.Context(), store.CreateStudentInput{
		FirstName: first,
		LastName:  last,
		DNI:       dni,
		CourseID:  strings.TrimSpace(body.CourseID),
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, st)
}

func (s *Server) handleUpdateStudent(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	var body struct {
		FirstName string `json:"first_name"`
		LastName  string `json:"last_name"`
		DNI       string `json:"dni"`
		CourseID  string `json:"course_id"`
		IsActive  *bool  `json:"is_active"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	first := strings.TrimSpace(body.FirstName)
	last := strings.TrimSpace(body.LastName)
	if first == "" || last == "" || strings.TrimSpace(body.CourseID) == "" {
		writeErr(w, domain.NewError(400, "Nombre, apellido y curso son obligatorios."))
		return
	}
	dni, err := domain.NormalizeDNI(body.DNI)
	if err != nil {
		writeErr(w, err)
		return
	}
	active := true
	if body.IsActive != nil {
		active = *body.IsActive
	}
	st, err := s.Store.UpdateStudent(r.Context(), id, store.UpdateStudentInput{
		FirstName: first,
		LastName:  last,
		DNI:       dni,
		CourseID:  strings.TrimSpace(body.CourseID),
		IsActive:  active,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, st)
}

func (s *Server) handleDeleteStudent(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if err := s.Store.DeleteStudent(r.Context(), id); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleAssignCard(w http.ResponseWriter, r *http.Request) {
	studentID := chi.URLParam(r, "id")
	var body struct {
		NfcUID        string `json:"nfc_uid"`
		ForceReassign bool   `json:"force_reassign"`
		DeviceID      string `json:"device_id"`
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
	claims := userFromCtx(r)
	assignedBy := ""
	if claims != nil {
		assignedBy = claims.UserID
	}
	st, err := s.Store.AssignCard(r.Context(), studentID, uid, assignedBy, body.ForceReassign)
	if err != nil {
		writeErr(w, err)
		return
	}
	if body.DeviceID != "" {
		s.Hub.BroadcastPairingSuccess(body.DeviceID, uid, st)
	}
	writeJSON(w, http.StatusOK, st)
}

func (s *Server) handleUnlinkCard(w http.ResponseWriter, r *http.Request) {
	studentID := chi.URLParam(r, "id")
	if err := s.Store.UnlinkCard(r.Context(), studentID); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleListCards(w http.ResponseWriter, r *http.Request) {
	cards, err := s.Store.ListCards(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, cards)
}
