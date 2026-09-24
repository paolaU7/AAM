package store

import (
	"context"
	"sort"
	"sync"
	"time"

	"github.com/aam/backend/internal/domain"
)

// Datos de autoservicio en memoria (fuera del struct principal para no tocar su constructor).
type memSelfService struct {
	mu        sync.Mutex
	avatars   map[string]memAvatar
	notices   map[string]domain.Notice
	divisions map[int]int // divisiones configuradas por año
}

type memAvatar struct {
	data []byte
	ct   string
}

var memSelf sync.Map // *MemoryStore -> *memSelfService

func (m *MemoryStore) self() *memSelfService {
	v, _ := memSelf.LoadOrStore(m, &memSelfService{avatars: map[string]memAvatar{}, notices: map[string]domain.Notice{}})
	return v.(*memSelfService)
}

func (m *MemoryStore) HasAvatar(_ context.Context, userID string) (bool, error) {
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	_, ok := s.avatars[userID]
	return ok, nil
}

func (m *MemoryStore) GetAvatar(_ context.Context, userID string) ([]byte, string, error) {
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	a, ok := s.avatars[userID]
	if !ok {
		return nil, "", domain.NewError(404, "Sin foto de perfil.")
	}
	return a.data, a.ct, nil
}

func (m *MemoryStore) SetAvatar(_ context.Context, userID string, data []byte, contentType string) error {
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	s.avatars[userID] = memAvatar{data: data, ct: contentType}
	return nil
}

func (m *MemoryStore) userName(id string) string {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return m.users[id].FullName
}

func (m *MemoryStore) CreateNotice(_ context.Context, senderID, message string) (domain.Notice, error) {
	n := domain.Notice{ID: domain.GenerateUUID(), SenderID: senderID, SenderName: m.userName(senderID), Message: message,
		CreatedAt: time.Now().UTC(), Status: domain.NoticePending}
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	s.notices[n.ID] = n
	return n, nil
}

func (m *MemoryStore) noticesWhere(match func(domain.Notice) bool) []domain.Notice {
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([]domain.Notice, 0)
	for _, n := range s.notices {
		if match(n) {
			out = append(out, n)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

func (m *MemoryStore) ListNoticesBySender(_ context.Context, senderID string) ([]domain.Notice, error) {
	return m.noticesWhere(func(n domain.Notice) bool { return n.SenderID == senderID }), nil
}

func (m *MemoryStore) ListNotices(context.Context) ([]domain.Notice, error) {
	return m.noticesWhere(func(domain.Notice) bool { return true }), nil
}

func (m *MemoryStore) MarkNoticeRead(_ context.Context, noticeID, readerID string) (domain.Notice, error) {
	readerName := m.userName(readerID)
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	n, ok := s.notices[noticeID]
	if !ok {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	if n.ReadAt == nil {
		now := time.Now().UTC()
		n.ReadAt, n.ReadBy = &now, readerName
		s.notices[noticeID] = n
	}
	return n, nil
}

func (m *MemoryStore) SetNoticeStatus(_ context.Context, noticeID, status, adminID string) (domain.Notice, error) {
	adminName := m.userName(adminID)
	s := m.self()
	s.mu.Lock()
	defer s.mu.Unlock()
	n, ok := s.notices[noticeID]
	if !ok {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	now := time.Now().UTC()
	n.Status, n.StatusUpdatedAt, n.StatusBy = status, &now, adminName
	if n.ReadAt == nil {
		n.ReadAt, n.ReadBy = &now, adminName
	}
	s.notices[noticeID] = n
	return n, nil
}

var _ SelfServiceStore = (*MemoryStore)(nil)
