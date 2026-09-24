package domain

import "time"

// Notice es un aviso que un preceptor envía a Dirección.
type Notice struct {
	ID         string     `json:"id"`
	SenderID   string     `json:"sender_id"`
	SenderName string     `json:"sender_name"`
	Message    string     `json:"message"`
	CreatedAt  time.Time  `json:"created_at"`
	ReadAt     *time.Time `json:"read_at"`
	ReadBy     string     `json:"read_by"`
	// Status es la gestión de Dirección: pending (inicial), noted ("A tener en cuenta"),
	// resolved o ignored. Cambiar el estado nunca duplica el aviso.
	Status          string     `json:"status"`
	StatusUpdatedAt *time.Time `json:"status_updated_at"`
	StatusBy        string     `json:"status_by"`
}

const (
	NoticePending  = "pending"
	NoticeNoted    = "noted"
	NoticeResolved = "resolved"
	NoticeIgnored  = "ignored"
)

// IsValidNoticeStatus valida los estados de un aviso.
func IsValidNoticeStatus(s string) bool {
	switch s {
	case NoticePending, NoticeNoted, NoticeResolved, NoticeIgnored:
		return true
	}
	return false
}

// MyProfile son los datos que cada usuario ve y edita de sí mismo.
type MyProfile struct {
	ID        string `json:"id"`
	Username  string `json:"username"`
	FullName  string `json:"full_name"`
	Role      string `json:"role"`
	HasAvatar bool   `json:"has_avatar"`
}

const (
	// MaxNoticeLength limita el largo de un aviso.
	MaxNoticeLength = 2000
	// MaxAvatarBytes limita el tamaño de la foto de perfil (2 MB).
	MaxAvatarBytes = 2 << 20
)
