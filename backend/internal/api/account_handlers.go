package api

import (
	"net/http"
	"strings"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
	"github.com/go-chi/chi/v5"
)

// requireAdmin limita una ruta a cuentas de dirección.
func (s *Server) requireAdmin(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		claims := userFromCtx(r)
		if claims == nil || claims.Role != domain.RoleAdmin {
			writeErr(w, domain.NewError(403, "Solo las cuentas de dirección pueden realizar esta acción."))
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) handleListAccounts(w http.ResponseWriter, r *http.Request) {
	accounts, err := s.Store.ListAccounts(r.Context())
	if err != nil {
		writeErr(w, err)
		return
	}
	// Indica qué cuentas tienen foto de perfil (para mostrarla en las tablas).
	if ss, ok := s.Store.(store.SelfServiceStore); ok {
		for i := range accounts {
			if has, err := ss.HasAvatar(r.Context(), accounts[i].ID); err == nil {
				accounts[i].HasAvatar = has
			}
		}
	}
	writeJSON(w, http.StatusOK, accounts)
}

func (s *Server) handleCreateAccount(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Username string `json:"username"`
		FullName string `json:"full_name"`
		Password string `json:"password"`
		Role     string `json:"role"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	username, err := domain.ValidateUsername(body.Username)
	if err != nil {
		writeErr(w, err)
		return
	}
	fullName := strings.TrimSpace(body.FullName)
	if fullName == "" {
		writeErr(w, domain.NewError(400, "El nombre y apellido es obligatorio."))
		return
	}
	if err := domain.ValidatePassword(body.Password); err != nil {
		writeErr(w, err)
		return
	}
	if body.Role != domain.RoleAdmin && body.Role != domain.RoleOperator {
		writeErr(w, domain.NewError(400, "El tipo de cuenta debe ser dirección o preceptor."))
		return
	}
	acc, err := s.Store.CreateAccount(r.Context(), store.CreateUserInput{
		Username: username,
		FullName: fullName,
		Password: body.Password,
		Role:     body.Role,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, acc)
}

func (s *Server) handleUpdateAccount(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	var body struct {
		Username string `json:"username"`
		FullName string `json:"full_name"`
		IsActive *bool  `json:"is_active"`
		Password string `json:"password"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	username, err := domain.ValidateUsername(body.Username)
	if err != nil {
		writeErr(w, err)
		return
	}
	fullName := strings.TrimSpace(body.FullName)
	if fullName == "" {
		writeErr(w, domain.NewError(400, "El nombre y apellido es obligatorio."))
		return
	}
	if body.Password != "" {
		if err := domain.ValidatePassword(body.Password); err != nil {
			writeErr(w, err)
			return
		}
	}
	active := true
	if body.IsActive != nil {
		active = *body.IsActive
	}
	if !active && userFromCtx(r).UserID == id {
		writeErr(w, domain.NewError(409, "No podés deshabilitar tu propia cuenta."))
		return
	}
	acc, err := s.Store.UpdateAccount(r.Context(), id, store.UpdateUserInput{
		Username: username,
		FullName: fullName,
		IsActive: active,
		Password: body.Password,
	})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, acc)
}

func (s *Server) handleDeleteAccount(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if userFromCtx(r).UserID == id {
		writeErr(w, domain.NewError(409, "No podés eliminar tu propia cuenta."))
		return
	}
	if err := s.Store.DeleteAccount(r.Context(), id); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleSetPreceptorCourses(w http.ResponseWriter, r *http.Request) {
	var body struct {
		CourseIDs []string `json:"course_ids"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	seen := map[string]bool{}
	ids := make([]string, 0, len(body.CourseIDs))
	for _, c := range body.CourseIDs {
		c = strings.TrimSpace(c)
		if c != "" && !seen[c] {
			seen[c] = true
			ids = append(ids, c)
		}
	}
	acc, err := s.Store.SetPreceptorCourses(r.Context(), chi.URLParam(r, "id"), ids)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, acc)
}
