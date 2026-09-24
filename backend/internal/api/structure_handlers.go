package api

import (
	"context"
	"net/http"
	"strconv"

	"github.com/aam/backend/internal/domain"
	"github.com/go-chi/chi/v5"
)

// divisionCount devuelve las divisiones configuradas para un año (mínimo MinDivisions).
func (s *Server) divisionCount(ctx context.Context, year int) (int, error) {
	counts, err := s.Store.ListDivisionCounts(ctx)
	if err != nil {
		return 0, err
	}
	if n := counts[year]; n >= domain.MinDivisions {
		return n, nil
	}
	return domain.MinDivisions, nil
}

// GET /api/course-structure — los 7 años con sus divisiones.
func (s *Server) handleGetCourseStructure(w http.ResponseWriter, r *http.Request) {
	out := make([]domain.YearDivisions, 0, domain.SchoolYears)
	for y := 1; y <= domain.SchoolYears; y++ {
		n, err := s.divisionCount(r.Context(), y)
		if err != nil {
			writeErr(w, err)
			return
		}
		out = append(out, domain.YearDivisions{Year: y, Divisions: n})
	}
	writeJSON(w, http.StatusOK, out)
}

// PUT /api/course-structure/{year} {"divisions": 5}
func (s *Server) handleSetCourseStructure(w http.ResponseWriter, r *http.Request) {
	year, err := strconv.Atoi(chi.URLParam(r, "year"))
	if err != nil || year < 1 || year > domain.SchoolYears {
		writeErr(w, domain.NewError(400, "El año debe estar entre 1 y 7."))
		return
	}
	var body struct {
		Divisions int `json:"divisions"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	if body.Divisions < domain.MinDivisions || body.Divisions > domain.MaxDivisions {
		writeErr(w, domain.Errorf(400, "Cada año debe tener entre %d y %d divisiones.", domain.MinDivisions, domain.MaxDivisions))
		return
	}
	if err := s.Store.SetDivisionCount(r.Context(), year, body.Divisions); err != nil {
		writeErr(w, err)
		return
	}
	writeJSON(w, http.StatusOK, domain.YearDivisions{Year: year, Divisions: body.Divisions})
}

// GET /api/accounts/{id}/avatar — Dirección ve la foto de cualquier cuenta.
func (s *Server) handleAccountAvatar(w http.ResponseWriter, r *http.Request) {
	ss, ok := s.selfStore(w)
	if !ok {
		return
	}
	data, ct, err := ss.GetAvatar(r.Context(), chi.URLParam(r, "id"))
	if err != nil {
		writeErr(w, err)
		return
	}
	w.Header().Set("Content-Type", ct)
	w.Header().Set("Cache-Control", "private, no-store")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}
