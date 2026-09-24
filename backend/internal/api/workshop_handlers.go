package api

import (
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"
)

func (s *Server) handleListWorkshopGroups(w http.ResponseWriter, r *http.Request) {
	groups, err := s.Store.ListWorkshopGroups(r.Context(), chi.URLParam(r, "id"))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, groups)
}

// handleCreateWorkshopGroup agrega el siguiente grupo del curso (Taller A, B, C...).
func (s *Server) handleCreateWorkshopGroup(w http.ResponseWriter, r *http.Request) {
	g, err := s.Store.CreateWorkshopGroup(r.Context(), chi.URLParam(r, "id"))
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, g)
}

func (s *Server) handleDeleteWorkshopGroup(w http.ResponseWriter, r *http.Request) {
	if err := s.Store.DeleteWorkshopGroup(r.Context(), chi.URLParam(r, "id")); err != nil {
		writeErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleSetStudentWorkshopGroup(w http.ResponseWriter, r *http.Request) {
	var body struct {
		WorkshopGroupID *string `json:"workshop_group_id"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	groupID := ""
	if body.WorkshopGroupID != nil {
		groupID = strings.TrimSpace(*body.WorkshopGroupID)
	}
	st, err := s.Store.SetStudentWorkshopGroup(r.Context(), chi.URLParam(r, "id"), groupID)
	if err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, st)
}
