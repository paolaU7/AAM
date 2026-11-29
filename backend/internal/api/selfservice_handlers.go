package api

import (
	"encoding/base64"
	"net/http"
	"strings"
	"unicode/utf8"

	"github.com/aam/backend/internal/auth"
	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
	"github.com/go-chi/chi/v5"
)

// Autoservicio: cada usuario edita SOLO su propio perfil (el id sale del token, nunca
// de la URL) y los preceptores envían avisos a Dirección desde su cuenta.

func (s *Server) selfStore(w http.ResponseWriter) (store.SelfServiceStore, bool) {
	ss, ok := s.Store.(store.SelfServiceStore)
	if !ok {
		writeErr(w, domain.NewError(501, "Esta función no está disponible con este almacenamiento."))
	}
	return ss, ok
}

func (s *Server) myProfile(r *http.Request, ss store.SelfServiceStore) (domain.MyProfile, error) {
	u, err := s.Store.GetUserByID(r.Context(), userFromCtx(r).UserID)
	if err != nil {
		return domain.MyProfile{}, err
	}
	has, err := ss.HasAvatar(r.Context(), u.ID)
	if err != nil {
		return domain.MyProfile{}, err
	}
	return domain.MyProfile{ID: u.ID, Username: u.Email, FullName: u.FullName, Role: u.Role, HasAvatar: has}, nil
}

// GET /api/me/profile
func (s *Server) handleGetMyProfile(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	p, err := s.myProfile(r, ss)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

// PUT /api/me/profile {"full_name": "..."}
func (s *Server) handleUpdateMyProfile(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	var body struct {
		FullName string `json:"full_name"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	name := strings.TrimSpace(body.FullName)
	if name == "" || utf8.RuneCountInString(name) > 120 {
		writeErr(w, domain.NewError(400, "Ingresá tu nombre y apellido (hasta 120 caracteres)."))
		return
	}
	u, err := s.Store.GetUserByID(r.Context(), userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	if _, err := s.Store.UpdateAccount(r.Context(), u.ID, store.UpdateUserInput{Username: u.Email, FullName: name, IsActive: u.IsActive}); err != nil {
		writeErr(w, err)
		return
	}
	p, err := s.myProfile(r, ss)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

// PUT /api/me/password {"current_password": "...", "new_password": "..."}
func (s *Server) handleChangeMyPassword(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Current string `json:"current_password"`
		New     string `json:"new_password"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	u, err := s.Store.GetUserByID(r.Context(), userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	if !auth.CheckPassword(u.PasswordHash, body.Current) {
		writeErr(w, domain.NewError(400, "La contraseña actual no es correcta."))
		return
	}
	if err := domain.ValidatePassword(body.New); err != nil {
		writeErr(w, err)
		return
	}
	if body.New == body.Current {
		writeErr(w, domain.NewError(400, "La contraseña nueva tiene que ser distinta de la actual."))
		return
	}
	if _, err := s.Store.UpdateAccount(r.Context(), u.ID, store.UpdateUserInput{
		Username: u.Email, FullName: u.FullName, IsActive: u.IsActive, Password: body.New,
	}); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// GET /api/me/avatar
func (s *Server) handleGetMyAvatar(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	data, ct, err := ss.GetAvatar(r.Context(), userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	w.Header().Set("Content-Type", ct)
	w.Header().Set("Cache-Control", "private, no-store")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}

var allowedAvatarTypes = map[string]bool{"image/jpeg": true, "image/png": true, "image/webp": true}

// PUT /api/me/avatar {"content_type": "image/jpeg", "file_base64": "..."} (máx. 2 MB)
func (s *Server) handleSetMyAvatar(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	var body struct {
		ContentType string `json:"content_type"`
		FileBase64  string `json:"file_base64"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	ct := strings.ToLower(strings.TrimSpace(body.ContentType))
	if !allowedAvatarTypes[ct] {
		writeErr(w, domain.NewError(400, "Subí una foto en formato JPG, PNG o WEBP."))
		return
	}
	data, err := base64.StdEncoding.DecodeString(body.FileBase64)
	if err != nil || len(data) == 0 {
		writeErr(w, domain.NewError(400, "La foto está dañada."))
		return
	}
	if len(data) > domain.MaxAvatarBytes {
		writeErr(w, domain.NewError(413, "La foto supera los 2 MB."))
		return
	}
	if err := ss.SetAvatar(r.Context(), userFromCtx(r).UserID, data, ct); err != nil {
		writeErr(w, err)
		return
	}
	p, err := s.myProfile(r, ss)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

// POST /api/preceptor/notices {"message": "..."} — solo preceptores, siempre desde su propia cuenta.
func (s *Server) handleCreateNotice(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	claims := userFromCtx(r)
	if claims.Role != domain.RoleOperator {
		writeErr(w, domain.NewError(403, "Los avisos a Dirección se envían desde una cuenta de preceptor."))
		return
	}
	var body struct {
		Message string `json:"message"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	msg := strings.TrimSpace(body.Message)
	if msg == "" {
		writeErr(w, domain.NewError(400, "Escribí el mensaje del aviso."))
		return
	}
	if utf8.RuneCountInString(msg) > domain.MaxNoticeLength {
		writeErr(w, domain.Errorf(400, "El aviso no puede superar los %d caracteres.", domain.MaxNoticeLength))
		return
	}
	n, err := ss.CreateNotice(r.Context(), claims.UserID, msg)
	if err != nil {
		writeErr(w, err)
		return
	}
	s.Hub.BroadcastNotice(n)
	writeJSON(w, http.StatusCreated, n)
}

// GET /api/preceptor/notices — avisos enviados por el propio preceptor.
func (s *Server) handleMyNotices(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	list, err := ss.ListNoticesBySender(r.Context(), userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

// GET /api/notices — Dirección: todos los avisos.
func (s *Server) handleListNotices(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	list, err := ss.ListNotices(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

// PUT /api/notices/{id}/status {"status": "pending|noted|resolved|ignored"} — solo Dirección.
func (s *Server) handleSetNoticeStatus(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	var body struct {
		Status string `json:"status"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if !domain.IsValidNoticeStatus(body.Status) {
		writeErr(w, domain.NewError(400, "Estado de aviso inválido."))
		return
	}
	n, err := ss.SetNoticeStatus(r.Context(), chi.URLParam(r, "id"), body.Status, userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, n)
}

// PUT /api/notices/{id}/read — Dirección marca un aviso como leído.
func (s *Server) handleReadNotice(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	n, err := ss.MarkNoticeRead(r.Context(), chi.URLParam(r, "id"), userFromCtx(r).UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, n)
}
