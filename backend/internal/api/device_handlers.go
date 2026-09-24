package api

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/aam/backend/internal/domain"
)

type deviceReadingBody struct {
	ID             string `json:"id"`
	RecordID       string `json:"record_id"`
	TagUID         string `json:"tag_uid"`
	DNI            string `json:"dni"`
	DeviceID       string `json:"device_id"` // Accepted for firmware compatibility, ignored for identity.
	EntryTimestamp string `json:"entry_timestamp"`
	RecordedAt     string `json:"recorded_at"`
}

func (b deviceReadingBody) resolveID() (string, error) {
	id := strings.TrimSpace(b.ID)
	recID := strings.TrimSpace(b.RecordID)
	if id != "" && recID != "" && id != recID {
		return "", domain.NewError(400, "Los campos id y record_id no coinciden.")
	}
	if id != "" {
		return id, nil
	}
	return recID, nil
}

func (b deviceReadingBody) resolveTimestamp(now time.Time) (time.Time, error) {
	raw := strings.TrimSpace(b.EntryTimestamp)
	if raw == "" {
		raw = strings.TrimSpace(b.RecordedAt)
	}
	if raw == "" {
		return now.UTC(), nil
	}
	ts, err := domain.ParseFlexibleTimestamp(raw)
	if err != nil {
		return time.Time{}, err
	}
	if err := domain.ValidateReadingTimestamp(ts, now); err != nil {
		return time.Time{}, err
	}
	return ts, nil
}

func (b deviceReadingBody) toAttendanceInput(totemID string, now time.Time) (domain.DeviceReadingInput, error) {
	id, err := b.resolveID()
	if err != nil {
		return domain.DeviceReadingInput{}, err
	}
	if err := domain.ValidateULID(id); err != nil {
		return domain.DeviceReadingInput{}, err
	}
	ts, err := b.resolveTimestamp(now)
	if err != nil {
		return domain.DeviceReadingInput{}, err
	}

	tag := strings.TrimSpace(b.TagUID)
	dni := strings.TrimSpace(b.DNI)
	if tag == "" && dni == "" {
		return domain.DeviceReadingInput{}, domain.NewError(400, "La lectura debe incluir tag_uid o dni.")
	}
	if tag != "" {
		tag, err = domain.NormalizeNFCUID(tag)
		if err != nil {
			return domain.DeviceReadingInput{}, err
		}
	}
	if dni != "" {
		dni, err = domain.NormalizeDNI(dni)
		if err != nil {
			return domain.DeviceReadingInput{}, err
		}
	}

	return domain.DeviceReadingInput{
		ID:             id,
		TagUID:         tag,
		DNI:            dni,
		TotemID:        totemID,
		EntryTimestamp: ts,
	}, nil
}

func (s *Server) markTotemAlive(ctx context.Context, totemID string) {
	now := time.Now().UTC()
	_ = s.Store.TouchTotem(ctx, totemID, now)
	s.Hub.RecordHeartbeat(totemID, now)
}

func (s *Server) deviceHealth(w http.ResponseWriter, r *http.Request) {
	totem := totemFromCtx(r)
	s.markTotemAlive(r.Context(), totem.ID)
	writeJSON(w, http.StatusOK, map[string]any{
		"status": "ok",
		"device": map[string]any{
			"id":       totem.ID,
			"name":     totem.Name,
			"location": totem.Location,
		},
	})
}

func (s *Server) deviceStatus(w http.ResponseWriter, r *http.Request) {
	totem := totemFromCtx(r)
	s.markTotemAlive(r.Context(), totem.ID)
	mode, timeoutSec := s.Hub.GetStatus(totem.ID)
	writeJSON(w, http.StatusOK, map[string]any{
		"status":          "ok",
		"device_id":       totem.ID,
		"mode":            mode,
		"timeout_seconds": timeoutSec,
	})
}

func (s *Server) deviceAttendance(w http.ResponseWriter, r *http.Request) {
	totem := totemFromCtx(r)
	s.markTotemAlive(r.Context(), totem.ID)

	var body deviceReadingBody
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}

	// In pairing mode, any NFC card scan is forwarded via SSE to the pairing workbench.
	if s.Hub.IsPairing(totem.ID) {
		rawTag := strings.TrimSpace(body.TagUID)
		if rawTag == "" {
			writeErr(w, domain.NewError(400, "En modo vinculación se requiere acercar una pulsera NFC (tag_uid)."))
			return
		}
		uid, err := domain.NormalizeNFCUID(rawTag)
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

	in, err := body.toAttendanceInput(totem.ID, time.Now().UTC())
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

func (s *Server) deviceSync(w http.ResponseWriter, r *http.Request) {
	totem := totemFromCtx(r)
	s.markTotemAlive(r.Context(), totem.ID)

	var body struct {
		Records []deviceReadingBody `json:"records"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if len(body.Records) > s.MaxSyncBatch {
		writeErr(w, domain.Errorf(413, "El lote supera el máximo de %d registros por sincronización.", s.MaxSyncBatch))
		return
	}

	now := time.Now().UTC()
	out := domain.BatchSyncResult{
		Accepted:   make([]string, 0),
		Duplicated: make([]string, 0),
		Rejected:   make([]domain.SyncRejection, 0),
	}

	for _, rec := range body.Records {
		refID, _ := rec.resolveID()
		in, err := rec.toAttendanceInput(totem.ID, now)
		if err != nil {
			out.Rejected = append(out.Rejected, domain.SyncRejection{ID: refID, Reason: err.Error()})
			continue
		}
		res, err := s.Store.IngestDeviceReading(r.Context(), in)
		if err != nil {
			out.Rejected = append(out.Rejected, domain.SyncRejection{ID: in.ID, Reason: err.Error()})
			continue
		}
		if res.Stored {
			out.Accepted = append(out.Accepted, in.ID)
			s.Hub.BroadcastAttendanceRecorded(res)
		} else {
			out.Duplicated = append(out.Duplicated, in.ID)
		}
	}

	writeJSON(w, http.StatusOK, out)
}
