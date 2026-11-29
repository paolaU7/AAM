package store

import (
	"context"
	"errors"
	"sync"

	"github.com/aam/backend/internal/domain"
	"github.com/jackc/pgx/v5"
)

// Foto de perfil y avisos a Dirección en tablas propias de AAM (no se modifica users):
//   - aam_user_profiles: foto de cada usuario.
//   - aam_notices: avisos de preceptores, con el estado de lectura de Dirección.
// Se crean al primer uso.

const sbSelfServiceDDL = `
	CREATE TABLE IF NOT EXISTS aam_user_profiles (
		user_id     UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
		avatar      BYTEA,
		avatar_type TEXT NOT NULL DEFAULT '',
		updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
	);
	CREATE TABLE IF NOT EXISTS aam_notices (
		id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
		sender_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
		message    TEXT NOT NULL CHECK (char_length(message) BETWEEN 1 AND 2000),
		created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
		read_at    TIMESTAMPTZ,
		read_by    UUID REFERENCES users(id) ON DELETE SET NULL
	);
	CREATE INDEX IF NOT EXISTS idx_aam_notices_created ON aam_notices(created_at DESC);
	-- Estado de gestión de Dirección (se agrega a la tabla si ya existía).
	ALTER TABLE aam_notices ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending';
	ALTER TABLE aam_notices ADD COLUMN IF NOT EXISTS status_updated_at TIMESTAMPTZ;
	ALTER TABLE aam_notices ADD COLUMN IF NOT EXISTS status_by UUID REFERENCES users(id) ON DELETE SET NULL;
	DO $$ BEGIN
		ALTER TABLE aam_notices ADD CONSTRAINT aam_notices_status_check
			CHECK (status IN ('pending', 'noted', 'resolved', 'ignored'));
	EXCEPTION WHEN duplicate_object THEN NULL; END $$;`

var (
	selfServiceMu    sync.Mutex
	selfServiceReady bool
)

func (p *SupabaseStore) ensureSelfServiceTables(ctx context.Context) error {
	selfServiceMu.Lock()
	defer selfServiceMu.Unlock()
	if selfServiceReady {
		return nil
	}
	if _, err := p.pool.Exec(ctx, sbSelfServiceDDL); err != nil {
		return err
	}
	selfServiceReady = true
	return nil
}

func (p *SupabaseStore) HasAvatar(ctx context.Context, userID string) (bool, error) {
	if !isUUID(userID) {
		return false, nil
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return false, err
	}
	var has bool
	err := p.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM aam_user_profiles WHERE user_id = $1::text::uuid AND avatar IS NOT NULL)`,
		userID).Scan(&has)
	return has, err
}

func (p *SupabaseStore) GetAvatar(ctx context.Context, userID string) ([]byte, string, error) {
	if !isUUID(userID) {
		return nil, "", domain.NewError(404, "Sin foto de perfil.")
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return nil, "", err
	}
	var data []byte
	var ct string
	err := p.pool.QueryRow(ctx, `SELECT avatar, avatar_type FROM aam_user_profiles WHERE user_id = $1::text::uuid AND avatar IS NOT NULL`,
		userID).Scan(&data, &ct)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, "", domain.NewError(404, "Sin foto de perfil.")
	}
	return data, ct, err
}

func (p *SupabaseStore) SetAvatar(ctx context.Context, userID string, data []byte, contentType string) error {
	if !isUUID(userID) {
		return domain.NewError(404, "Usuario no encontrado.")
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return err
	}
	_, err := p.pool.Exec(ctx, `
		INSERT INTO aam_user_profiles (user_id, avatar, avatar_type, updated_at) VALUES ($1::text::uuid, $2, $3, NOW())
		ON CONFLICT (user_id) DO UPDATE SET avatar = EXCLUDED.avatar, avatar_type = EXCLUDED.avatar_type, updated_at = NOW()`,
		userID, data, contentType)
	return err
}

const sbNoticeSelect = `
	SELECT n.id::text, n.sender_id::text, COALESCE(s.full_name, ''), n.message, n.created_at, n.read_at, COALESCE(r.full_name, ''),
	       n.status, n.status_updated_at, COALESCE(b.full_name, '')
	FROM aam_notices n
	LEFT JOIN users s ON s.id = n.sender_id
	LEFT JOIN users r ON r.id = n.read_by
	LEFT JOIN users b ON b.id = n.status_by`

func scanNotice(row pgx.Row) (domain.Notice, error) {
	var n domain.Notice
	err := row.Scan(&n.ID, &n.SenderID, &n.SenderName, &n.Message, &n.CreatedAt, &n.ReadAt, &n.ReadBy,
		&n.Status, &n.StatusUpdatedAt, &n.StatusBy)
	return n, err
}

func (p *SupabaseStore) listNotices(ctx context.Context, where string, args ...any) ([]domain.Notice, error) {
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return nil, err
	}
	rows, err := p.pool.Query(ctx, sbNoticeSelect+where+` ORDER BY n.created_at DESC LIMIT 200`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]domain.Notice, 0)
	for rows.Next() {
		n, err := scanNotice(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, rows.Err()
}

func (p *SupabaseStore) CreateNotice(ctx context.Context, senderID, message string) (domain.Notice, error) {
	if !isUUID(senderID) {
		return domain.Notice{}, domain.NewError(400, "No se pudo identificar al remitente.")
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return domain.Notice{}, err
	}
	var id string
	if err := p.pool.QueryRow(ctx, `INSERT INTO aam_notices (sender_id, message) VALUES ($1::text::uuid, $2) RETURNING id::text`,
		senderID, message).Scan(&id); err != nil {
		return domain.Notice{}, err
	}
	return scanNotice(p.pool.QueryRow(ctx, sbNoticeSelect+` WHERE n.id = $1::text::uuid`, id))
}

func (p *SupabaseStore) ListNoticesBySender(ctx context.Context, senderID string) ([]domain.Notice, error) {
	if !isUUID(senderID) {
		return []domain.Notice{}, nil
	}
	return p.listNotices(ctx, ` WHERE n.sender_id = $1::text::uuid`, senderID)
}

func (p *SupabaseStore) ListNotices(ctx context.Context) ([]domain.Notice, error) {
	return p.listNotices(ctx, "")
}

func (p *SupabaseStore) MarkNoticeRead(ctx context.Context, noticeID, readerID string) (domain.Notice, error) {
	if !isUUID(noticeID) {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return domain.Notice{}, err
	}
	var reader *string
	if isUUID(readerID) {
		reader = &readerID
	}
	// Solo se registra la primera lectura.
	tag, err := p.pool.Exec(ctx, `
		UPDATE aam_notices SET read_at = COALESCE(read_at, NOW()), read_by = COALESCE(read_by, $2::text::uuid)
		WHERE id = $1::text::uuid`, noticeID, reader)
	if err != nil {
		return domain.Notice{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	return scanNotice(p.pool.QueryRow(ctx, sbNoticeSelect+` WHERE n.id = $1::text::uuid`, noticeID))
}

func (p *SupabaseStore) SetNoticeStatus(ctx context.Context, noticeID, status, adminID string) (domain.Notice, error) {
	if !isUUID(noticeID) {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	if err := p.ensureSelfServiceTables(ctx); err != nil {
		return domain.Notice{}, err
	}
	var by *string
	if isUUID(adminID) {
		by = &adminID
	}
	// Actualiza la misma fila (nunca inserta) y, de paso, lo marca leído.
	tag, err := p.pool.Exec(ctx, `
		UPDATE aam_notices
		SET status = $2, status_updated_at = NOW(), status_by = $3::text::uuid,
		    read_at = COALESCE(read_at, NOW()), read_by = COALESCE(read_by, $3::text::uuid)
		WHERE id = $1::text::uuid`, noticeID, status, by)
	if err != nil {
		return domain.Notice{}, err
	}
	if tag.RowsAffected() == 0 {
		return domain.Notice{}, domain.NewError(404, "Aviso no encontrado.")
	}
	return scanNotice(p.pool.QueryRow(ctx, sbNoticeSelect+` WHERE n.id = $1::text::uuid`, noticeID))
}

var _ SelfServiceStore = (*SupabaseStore)(nil)
