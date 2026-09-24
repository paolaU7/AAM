package store

import (
	"context"

	"github.com/aam/backend/internal/domain"
)

// SelfServiceStore agrega la foto de perfil y los avisos de preceptores a Dirección.
// Lo implementan los stores de Supabase y de memoria; el resto responde 501 desde la API.
// El nombre y la contraseña se cambian con UpdateAccount (Repository).
type SelfServiceStore interface {
	HasAvatar(ctx context.Context, userID string) (bool, error)
	GetAvatar(ctx context.Context, userID string) (data []byte, contentType string, err error)
	SetAvatar(ctx context.Context, userID string, data []byte, contentType string) error

	CreateNotice(ctx context.Context, senderID, message string) (domain.Notice, error)
	ListNoticesBySender(ctx context.Context, senderID string) ([]domain.Notice, error)
	ListNotices(ctx context.Context) ([]domain.Notice, error)
	MarkNoticeRead(ctx context.Context, noticeID, readerID string) (domain.Notice, error)
	// SetNoticeStatus cambia el estado de gestión de un aviso (lo conserva siempre).
	SetNoticeStatus(ctx context.Context, noticeID, status, adminID string) (domain.Notice, error)
}
