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
