package api

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/realtime"
	"github.com/go-chi/chi/v5"
)

func (s *Server) handleListTotems(w http.ResponseWriter, r *http.Request) {
	totems, err := s.Store.ListTotems(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, s.Hub.EnrichTotems(totems))
}

func (s *Server) handleCreateTotem(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Name     string `json:"name"`
		Location string `json:"location"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	name := strings.TrimSpace(body.Name)
	location := strings.TrimSpace(body.Location)
	if name == "" {
		writeErr(w, domain.NewError(400, "El nombre del tótem es obligatorio."))
		return
	}
	created, err := s.Store.CreateTotem(r.Context(), name, location)
	if err != nil {
		writeErr(w, err)
		return
	}
	enriched := s.Hub.EnrichTotems([]domain.Totem{created.Totem})
	created.Totem = enriched[0]
	writeJSON(w, http.StatusCreated, created)
}

func (s *Server) handleUpdateTotem(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	var body struct {
		Name     string `json:"name"`
		Location string `json:"location"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	name := strings.TrimSpace(body.Name)
	if name == "" {
		writeErr(w, domain.NewError(400, "El nombre del tótem es obligatorio."))
		return
	}
	t, err := s.Store.UpdateTotem(r.Context(), id, name, strings.TrimSpace(body.Location))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, s.Hub.EnrichTotems([]domain.Totem{t})[0])
}

func (s *Server) handleRevokeTotem(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	t, err := s.Store.SetTotemRevoked(r.Context(), id, true)
	if err != nil {
		writeErr(w, err)
		return
	}
	s.Hub.SetMode(id, realtime.ModeAttendance, "")
	writeJSON(w, http.StatusOK, s.Hub.EnrichTotems([]domain.Totem{t})[0])
}

func (s *Server) handleRestoreTotem(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	t, err := s.Store.SetTotemRevoked(r.Context(), id, false)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, s.Hub.EnrichTotems([]domain.Totem{t})[0])
}

func (s *Server) handleRotateTotemKey(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	created, err := s.Store.RotateTotemKey(r.Context(), id)
	if err != nil {
		writeErr(w, err)
		return
	}
	created.Totem = s.Hub.EnrichTotems([]domain.Totem{created.Totem})[0]
	writeJSON(w, http.StatusOK, created)
}

func (s *Server) handleSetTotemMode(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	totem, err := s.Store.GetTotemByID(r.Context(), id)
	if err != nil {
		writeErr(w, err)
		return
	}
	if totem.IsRevoked {
		writeErr(w, domain.NewError(409, "No podés cambiar el modo de un tótem revocado."))
		return
	}

	var body struct {
		Mode     string `json:"mode"`
		CourseID string `json:"course_id"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	mode := strings.TrimSpace(body.Mode)
	if mode != realtime.ModeAttendance && mode != realtime.ModePairing {
		writeErr(w, domain.NewError(400, "Modo inválido; usá 'attendance' o 'pairing'."))
		return
	}

	sess := s.Hub.SetMode(id, mode, body.CourseID)
	_, rem := s.Hub.GetStatus(id)
	writeJSON(w, http.StatusOK, map[string]any{
		"device_id":       sess.DeviceID,
		"mode":            sess.Mode,
		"course_id":       sess.CourseID,
		"timeout_seconds": rem,
	})
}

// handleSimulateScan simulates a physical ESP32 scan (NFC or DNI) from the web UI.
func (s *Server) handleSimulateScan(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	totem, err := s.Store.GetTotemByID(r.Context(), id)
	if err != nil {
		writeErr(w, err)
		return
	}
	if totem.IsRevoked {
		writeErr(w, domain.NewError(403, "El tótem está revocado."))
		return
	}

	var body struct {
		TagUID string `json:"tag_uid"`
		DNI    string `json:"dni"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}

	s.markTotemAlive(r.Context(), totem.ID)

	if s.Hub.IsPairing(totem.ID) {
		uidRaw := strings.TrimSpace(body.TagUID)
		if uidRaw == "" {
			uidRaw = domain.RandomHex(4)
		}
		uid, err := domain.NormalizeNFCUID(uidRaw)
		if err != nil {
			writeErr(w, err)
			return
		}
		s.Hub.RenewPairing(totem.ID)
		owner, err := s.Store.FindCardOwner(r.Context(), uid)
		if err != nil {
			writeErr(w, err)
			return
		}
		s.Hub.BroadcastCardScanned(totem.ID, uid, owner)
		writeJSON(w, http.StatusOK, map[string]any{
			"status":         "pairing_scanned",
			"card_uid":       uid,
			"previous_owner": owner,
		})
		return
	}

	now := time.Now().UTC()
	reading := deviceReadingBody{
		ID:             domain.GenerateULID(now),
		TagUID:         body.TagUID,
		DNI:            body.DNI,
		EntryTimestamp: now.Format(time.RFC3339),
	}
	in, err := reading.toAttendanceInput(totem.ID, now)
	if err != nil {
		writeErr(w, err)
		return
	}
	res, err := s.Store.IngestDeviceReading(r.Context(), in)
	if err != nil {
		writeErr(w, err)
		return
	}
	s.Hub.BroadcastAttendanceRecorded(res)
	statusCode := http.StatusOK
	if res.Stored {
		statusCode = http.StatusCreated
	}
	writeJSON(w, statusCode, map[string]any{
		"id":                 res.ID,
		"stored":             res.Stored,
		"already_registered": res.AlreadyRegistered,
		"status":             res.Status,
		"student_name":       res.StudentName,
	})
}

func (s *Server) handleEventStream(w http.ResponseWriter, r *http.Request) {
	flusher, ok := w.(http.Flusher)
	if !ok {
		writeErr(w, domain.NewError(400, "Streaming SSE no soportado."))
		return
	}

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")
	w.Header().Set("X-Accel-Buffering", "no")

	ch, cancel := s.Hub.Subscribe()
	defer cancel()

	fmt.Fprint(w, ": connected\n\n")
	flusher.Flush()

	keepalive := time.NewTicker(20 * time.Second)
	defer keepalive.Stop()

	ctx := r.Context()
	for {
		select {
		case <-ctx.Done():
			return
		case <-keepalive.C:
			fmt.Fprint(w, ": ping\n\n")
			flusher.Flush()
		case ev, open := <-ch:
			if !open {
				return
			}
			fmt.Fprintf(w, "event: %s\ndata: %s\n\n", ev.Name, string(ev.Data))
			flusher.Flush()
		}
	}
}
