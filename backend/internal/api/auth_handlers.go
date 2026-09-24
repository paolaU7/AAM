package api

import (
	"net/http"
	"strings"

	"github.com/aam/backend/internal/auth"
	"github.com/aam/backend/internal/domain"
)

func (s *Server) handleLogin(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	email := strings.TrimSpace(body.Email)
	if email == "" || body.Password == "" {
		writeErr(w, domain.NewError(400, "Ingresá usuario y contraseña."))
		return
	}
	u, err := s.Store.GetUserByEmail(r.Context(), email)
	if err != nil {
		writeErr(w, domain.NewError(401, "Credenciales inválidas."))
		return
	}
	if !u.IsActive {
		writeErr(w, domain.NewError(403, "El usuario está deshabilitado."))
		return
	}
	if !auth.CheckPassword(u.PasswordHash, body.Password) {
		writeErr(w, domain.NewError(401, "Credenciales inválidas."))
		return
	}
	token, err := s.JWT.Sign(*u)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"access_token": token,
		"token_type":   "bearer",
		"user": map[string]any{
			"id":        u.ID,
			"email":     u.Email,
			"full_name": u.FullName,
			"role":      u.Role,
		},
	})
}

func (s *Server) handleMe(w http.ResponseWriter, r *http.Request) {
	claims := userFromCtx(r)
	u, err := s.Store.GetUserByID(r.Context(), claims.UserID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"id":        u.ID,
		"email":     u.Email,
		"full_name": u.FullName,
		"role":      u.Role,
	})
}
