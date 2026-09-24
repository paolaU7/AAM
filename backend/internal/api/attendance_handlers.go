package api

import (
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
	"github.com/aam/backend/internal/xlsx"
	"github.com/go-chi/chi/v5"
)

func (s *Server) handleDashboardSummary(w http.ResponseWriter, r *http.Request) {
	dateStr := strings.TrimSpace(r.URL.Query().Get("date"))
	summary, err := s.Store.GetDashboardSummary(r.Context(), dateStr)
	if err != nil {
		writeErr(w, err)
		return
	}

	totems, err := s.Store.ListTotems(r.Context())
	if err == nil {
		enriched := s.Hub.EnrichTotems(totems)
		summary.TotalTotems = len(enriched)
		online := 0
		pairing := 0
		for _, t := range enriched {
			if t.Online {
				online++
			}
			if t.Mode == "pairing" {
				pairing++
			}
		}
		summary.OnlineTotems = online
		summary.PairingTotems = pairing
	}

	writeJSON(w, http.StatusOK, summary)
}

func (s *Server) handleGetSettings(w http.ResponseWriter, r *http.Request) {
	cfg, err := s.Store.GetSchoolConfig(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, cfg)
}

func (s *Server) handleUpdateSettings(w http.ResponseWriter, r *http.Request) {
	var body struct {
		InstitutionName       string `json:"institution_name"`
		DefaultStartTime      string `json:"default_start_time"`
		LateToleranceMinutes  int    `json:"late_tolerance_minutes"`
		AbsentAfterMinutes    int    `json:"absent_after_minutes"`
		PairingTimeoutSeconds int    `json:"pairing_timeout_seconds"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	name := strings.TrimSpace(body.InstitutionName)
	if name == "" {
		writeErr(w, domain.NewError(400, "El nombre de la institución es obligatorio."))
		return
	}
	startTime, err := domain.ValidateHHMM(body.DefaultStartTime)
	if err != nil {
		writeErr(w, err)
		return
	}
	if body.LateToleranceMinutes < 0 || body.AbsentAfterMinutes < 0 || body.PairingTimeoutSeconds < 30 {
		writeErr(w, domain.NewError(400, "Los tiempos de tolerancia y timeout deben ser válidos."))
		return
	}

	updated, err := s.Store.UpdateSchoolConfig(r.Context(), domain.SchoolConfig{
		InstitutionName:       name,
		DefaultStartTime:      startTime,
		LateToleranceMinutes:  body.LateToleranceMinutes,
		AbsentAfterMinutes:    body.AbsentAfterMinutes,
		PairingTimeoutSeconds: body.PairingTimeoutSeconds,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	s.Hub.SetPairingTimeout(time.Duration(updated.PairingTimeoutSeconds) * time.Second)
	writeJSON(w, http.StatusOK, updated)
}

func (s *Server) handleListAttendance(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	filter := store.AttendanceFilter{
		Date:     strings.TrimSpace(q.Get("date")),
		CourseID: strings.TrimSpace(q.Get("course_id")),
		TotemID:  strings.TrimSpace(q.Get("totem_id")),
		Status:   strings.TrimSpace(q.Get("status")),
		Source:   strings.TrimSpace(q.Get("source")),
		Search:   strings.TrimSpace(q.Get("q")),
	}
	records, err := s.Store.ListAttendance(r.Context(), filter)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, records)
}

func (s *Server) handleManualAttendance(w http.ResponseWriter, r *http.Request) {
	var body struct {
		StudentID      string `json:"student_id"`
		Status         string `json:"status"`
		EntryTimestamp string `json:"entry_timestamp"`
		Note           string `json:"note"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if strings.TrimSpace(body.StudentID) == "" {
		writeErr(w, domain.NewError(400, "Indicá el alumno."))
		return
	}
	if !domain.IsValidAttendanceStatus(body.Status) {
		writeErr(w, domain.NewError(400, "Estado de asistencia inválido."))
		return
	}
	ts := time.Now().UTC()
	if strings.TrimSpace(body.EntryTimestamp) != "" {
		parsed, err := domain.ParseFlexibleTimestamp(body.EntryTimestamp)
		if err != nil {
			writeErr(w, err)
			return
		}
		ts = parsed
	}
	claims := userFromCtx(r)
	recBy := ""
	if claims != nil {
		recBy = claims.UserID
	}
	rec, err := s.Store.RecordManualAttendance(r.Context(), store.ManualAttendanceInput{
		StudentID:      strings.TrimSpace(body.StudentID),
		Status:         body.Status,
		EntryTimestamp: ts,
		Note:           strings.TrimSpace(body.Note),
		RecordedBy:     recBy,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	s.Hub.BroadcastAttendanceRecorded(domain.DeviceIngestResult{
		ID:          rec.ID,
		Stored:      true,
		Status:      rec.Status,
		StudentName: rec.StudentName,
		Record:      &rec,
	})
	writeJSON(w, http.StatusCreated, rec)
}

func (s *Server) handleUpdateAttendance(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	var body struct {
		Status string `json:"status"`
		Note   string `json:"note"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if !domain.IsValidAttendanceStatus(body.Status) {
		writeErr(w, domain.NewError(400, "Estado de asistencia inválido."))
		return
	}
	rec, err := s.Store.UpdateAttendanceStatus(r.Context(), id, body.Status, strings.TrimSpace(body.Note))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, rec)
}

// handleExportXLSX descarga la asistencia filtrada como planilla Excel (.xlsx).
func (s *Server) handleExportXLSX(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	filter := store.AttendanceFilter{
		Date:     strings.TrimSpace(q.Get("date")),
		CourseID: strings.TrimSpace(q.Get("course_id")),
		TotemID:  strings.TrimSpace(q.Get("totem_id")),
		Status:   strings.TrimSpace(q.Get("status")),
		Source:   strings.TrimSpace(q.Get("source")),
		Search:   strings.TrimSpace(q.Get("q")),
	}
	records, err := s.Store.ListAttendance(r.Context(), filter)
	if err != nil {
		writeErr(w, err)
		return
	}

	statusLabel := map[string]string{domain.StatusPresent: "Presente", domain.StatusLate: "Tarde", domain.StatusAbsent: "Ausente",
		domain.StatusAbsentWithPresence: "Ausente con presencia"}
	sourceLabel := map[string]string{domain.SourceNFC: "Pulsera NFC", domain.SourceDNI: "DNI", domain.SourceManual: "Manual"}
	label := func(m map[string]string, v string) string {
		if l, ok := m[v]; ok {
			return l
		}
		return v
	}
	rows := [][]xlsx.Cell{{xlsx.B("Fecha"), xlsx.B("Hora"), xlsx.B("Alumno"), xlsx.B("DNI"), xlsx.B("Curso"),
		xlsx.B("Estado"), xlsx.B("Fuente"), xlsx.B("Tótem"), xlsx.B("Observación")}}
	for _, rec := range records {
		local := rec.EntryTimestamp.In(domain.SchoolTZ)
		rows = append(rows, []xlsx.Cell{
			xlsx.S(rec.AttendanceDate), xlsx.S(local.Format("15:04:05")), xlsx.S(rec.StudentName), xlsx.S(rec.StudentDNI),
			xlsx.S(rec.CourseName), xlsx.S(label(statusLabel, rec.Status)), xlsx.S(label(sourceLabel, rec.Source)),
			xlsx.S(rec.TotemName), xlsx.S(rec.Note),
		})
	}
	data, err := xlsx.Build(xlsx.Sheet{Name: "Asistencia", Rows: rows, FreezeHeader: true,
		Widths: []float64{12, 10, 30, 13, 12, 11, 13, 20, 30}})
	if err != nil {
		writeErr(w, err)
		return
	}
	filename := "AAM - Asistencia"
	if filter.Date != "" {
		filename += " " + filter.Date
	}
	writeXLSX(w, filename+".xlsx", data)
}

// writeXLSX envía una planilla Excel como descarga.
func writeXLSX(w http.ResponseWriter, filename string, data []byte) {
	w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	w.Header().Set("Content-Disposition", "attachment; filename=\""+filename+"\"; filename*=UTF-8''"+url.PathEscape(filename))
	w.Header().Set("Content-Length", strconv.Itoa(len(data)))
	_, _ = w.Write(data)
}
