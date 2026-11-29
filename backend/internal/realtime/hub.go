package realtime

import (
	"encoding/json"
	"sync"
	"time"

	"github.com/aam/backend/internal/domain"
)

const (
	ModeAttendance = "attendance"
	ModePairing    = "pairing"
	OnlineWindow   = 20 * time.Second
)

type PairingSession struct {
	DeviceID     string    `json:"device_id"`
	Mode         string    `json:"mode"`
	CourseID     string    `json:"course_id,omitempty"`
	LastActivity time.Time `json:"last_activity"`
	ExpiresAt    time.Time `json:"expires_at"`
}

type Event struct {
	Name string
	Data []byte
}

// Hub coordinates totem pairing mode, heartbeat/online windows, and SSE fan-out.
type Hub struct {
	mu          sync.RWMutex
	sessions    map[string]*PairingSession
	lastSeen    map[string]time.Time
	subscribers map[chan Event]struct{}
	timeout     time.Duration
}

func NewHub(pairingTimeout time.Duration) *Hub {
	if pairingTimeout <= 0 {
		pairingTimeout = 10 * time.Minute
	}
	return &Hub{
		sessions:    make(map[string]*PairingSession),
		lastSeen:    make(map[string]time.Time),
		subscribers: make(map[chan Event]struct{}),
		timeout:     pairingTimeout,
	}
}

func (h *Hub) SetPairingTimeout(d time.Duration) {
	if d <= 0 {
		return
	}
	h.mu.Lock()
	h.timeout = d
	h.mu.Unlock()
}

func (h *Hub) Subscribe() (chan Event, func()) {
	h.mu.Lock()
	defer h.mu.Unlock()
	ch := make(chan Event, 64)
	h.subscribers[ch] = struct{}{}
	return ch, func() {
		h.mu.Lock()
		defer h.mu.Unlock()
		if _, ok := h.subscribers[ch]; ok {
			delete(h.subscribers, ch)
			close(ch)
		}
	}
}

func (h *Hub) broadcast(name string, payload any) {
	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}
	ev := Event{Name: name, Data: raw}
	h.mu.RLock()
	defer h.mu.RUnlock()
	for ch := range h.subscribers {
		select {
		case ch <- ev:
		default:
		}
	}
}

// RecordHeartbeat updates a totem's last-seen timestamp and notifies SSE subscribers.
func (h *Hub) RecordHeartbeat(totemID string, at time.Time) {
	h.mu.Lock()
	prev, hadPrev := h.lastSeen[totemID]
	h.lastSeen[totemID] = at.UTC()
	h.mu.Unlock()

	if !hadPrev || at.Sub(prev) >= 4*time.Second {
		mode, _ := h.GetStatus(totemID)
		h.broadcast("device_heartbeat", map[string]any{
			"device_id":    totemID,
			"online":       true,
			"mode":         mode,
			"last_seen_at": at.UTC().Format(time.RFC3339),
		})
	}
}

// IsOnline reports whether a totem communicated within OnlineWindow.
func (h *Hub) IsOnline(totemID string, dbLastSeen *time.Time) bool {
	h.mu.RLock()
	memSeen, ok := h.lastSeen[totemID]
	h.mu.RUnlock()

	now := time.Now().UTC()
	if ok && now.Sub(memSeen) <= OnlineWindow {
		return true
	}
	if dbLastSeen != nil && now.Sub(*dbLastSeen) <= OnlineWindow {
		return true
	}
	return false
}

// GetStatus returns the active mode and remaining timeout seconds for a totem.
func (h *Hub) GetStatus(totemID string) (string, int) {
	h.mu.Lock()
	defer h.mu.Unlock()

	s, ok := h.sessions[totemID]
	if !ok {
		return ModeAttendance, int(h.timeout.Seconds())
	}
	now := time.Now()
	if s.Mode == ModePairing && now.After(s.ExpiresAt) {
		s.Mode = ModeAttendance
		s.CourseID = ""
		go h.broadcast("device_mode_changed", map[string]any{
			"device_id":       totemID,
			"mode":            ModeAttendance,
			"timeout_seconds": 0,
		})
		return ModeAttendance, int(h.timeout.Seconds())
	}
	if s.Mode != ModePairing {
		return ModeAttendance, 0
	}
	rem := int(time.Until(s.ExpiresAt).Seconds())
	if rem < 0 {
		rem = 0
	}
	return s.Mode, rem
}

func (h *Hub) IsPairing(totemID string) bool {
	mode, _ := h.GetStatus(totemID)
	return mode == ModePairing
}

func (h *Hub) SetMode(totemID, mode, courseID string) PairingSession {
	if mode != ModePairing {
		mode = ModeAttendance
	}
	h.mu.Lock()
	now := time.Now().UTC()
	timeoutSec := 0
	expiresAt := now
	if mode == ModePairing {
		timeoutSec = int(h.timeout.Seconds())
		expiresAt = now.Add(h.timeout)
	}
	s := &PairingSession{
		DeviceID:     totemID,
		Mode:         mode,
		CourseID:     courseID,
		LastActivity: now,
		ExpiresAt:    expiresAt,
	}
	h.sessions[totemID] = s
	h.mu.Unlock()

	h.broadcast("device_mode_changed", map[string]any{
		"device_id":       totemID,
		"mode":            mode,
		"course_id":       courseID,
		"timeout_seconds": timeoutSec,
	})
	return *s
}

func (h *Hub) RenewPairing(totemID string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if s, ok := h.sessions[totemID]; ok && s.Mode == ModePairing {
		now := time.Now().UTC()
		s.LastActivity = now
		s.ExpiresAt = now.Add(h.timeout)
	}
}

func (h *Hub) BroadcastCardScanned(totemID, cardUID string, prev *domain.CardOwner) {
	h.broadcast("card_scanned", map[string]any{
		"device_id":      totemID,
		"card_uid":       cardUID,
		"scanned_at":     time.Now().UTC().Format(time.RFC3339),
		"previous_owner": prev,
	})
}

func (h *Hub) BroadcastPairingSuccess(totemID, cardUID string, st domain.Student) {
	h.broadcast("pairing_success", map[string]any{
		"device_id":    totemID,
		"card_uid":     cardUID,
		"student_id":   st.ID,
		"student_name": st.FullName(),
		"course_name":  st.CourseName,
		"paired_at":    time.Now().UTC().Format(time.RFC3339),
	})
}

// BroadcastNotice avisa en vivo a Dirección que un preceptor envió un aviso.
func (h *Hub) BroadcastNotice(n domain.Notice) {
	h.broadcast("notice_created", map[string]any{
		"id":          n.ID,
		"sender_id":   n.SenderID,
		"sender_name": n.SenderName,
		"created_at":  n.CreatedAt,
	})
}

func (h *Hub) BroadcastAttendanceRecorded(res domain.DeviceIngestResult) {
	if res.Record == nil {
		return
	}
	rec := res.Record
	h.broadcast("attendance_recorded", map[string]any{
		"id":                 rec.ID,
		"student_id":         rec.StudentID,
		"student_name":       rec.StudentName,
		"student_dni":        rec.StudentDNI,
		"course_id":          rec.CourseID,
		"course_name":        rec.CourseName,
		"totem_id":           rec.TotemID,
		"totem_name":         rec.TotemName,
		"status":             rec.Status,
		"source":             rec.Source,
		"entry_timestamp":    rec.EntryTimestamp.Format(time.RFC3339),
		"already_registered": res.AlreadyRegistered,
	})
}

func (h *Hub) EnrichTotems(totems []domain.Totem) []domain.Totem {
	out := make([]domain.Totem, len(totems))
	for i, t := range totems {
		mode, rem := h.GetStatus(t.ID)
		t.Mode = mode
		t.TimeoutSeconds = rem
		t.Online = h.IsOnline(t.ID, t.LastSeenAt)
		out[i] = t
	}
	return out
}
