package api

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"

	"github.com/aam/backend/internal/auth"
	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/realtime"
	"github.com/aam/backend/internal/store"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/go-chi/cors"
)

const maxRequestBodyBytes = 1 << 20 // 1 MiB

// maxCertificateUploadBytes: límite para subir certificados médicos (archivo de 5 MB en base64).
const maxCertificateUploadBytes = 8 << 20

type ctxKey string

const (
	ctxTotemKey ctxKey = "aam_totem"
	ctxUserKey  ctxKey = "aam_user"
)

type Server struct {
	Store        store.Repository
	Hub          *realtime.Hub
	JWT          *auth.Manager
	MaxSyncBatch int
	CORSOrigins  []string
}

func NewServer(repo store.Repository, hub *realtime.Hub, jwtMgr *auth.Manager, maxBatch int, corsOrigins []string) *Server {
	if maxBatch <= 0 {
		maxBatch = 200
	}
	if len(corsOrigins) == 0 {
		corsOrigins = []string{"*"}
	}
	return &Server{
		Store:        repo,
		Hub:          hub,
		JWT:          jwtMgr,
		MaxSyncBatch: maxBatch,
		CORSOrigins:  corsOrigins,
	}
}

func (s *Server) Router() http.Handler {
	r := chi.NewRouter()
	r.Use(middleware.Recoverer)
	r.Use(middleware.RealIP)
	r.Use(cors.Handler(cors.Options{
		AllowedOrigins:   s.CORSOrigins,
		AllowedMethods:   []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type", "X-API-Key", "Cache-Control"},
		ExposedHeaders:   []string{"Content-Disposition"},
		AllowCredentials: false,
		MaxAge:           300,
	}))
	r.Use(limitBodySize(maxRequestBodyBytes))

	r.Get("/health", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":  "ok",
			"service": "aam-backend",
		})
	})

	// Firmware ESP32 routes (compatible with reader f3ba715 contract)
	r.Route("/device", func(r chi.Router) {
		r.Use(s.requireDeviceAPIKey)
		r.Get("/health", s.deviceHealth)
		r.Get("/status", s.deviceStatus)
		r.Post("/attendance", s.deviceAttendance)
		r.Post("/sync", s.deviceSync)
	})

	// Web console API routes
	r.Route("/api", func(r chi.Router) {
		r.Post("/auth/login", s.handleLogin)

		r.Group(func(r chi.Router) {
			r.Use(s.requireUserJWT)

			r.Get("/auth/me", s.handleMe)

			// Perfil propio: el usuario sale del token, nunca de la URL.
			r.Get("/me/profile", s.handleGetMyProfile)
			r.Put("/me/profile", s.handleUpdateMyProfile)
			r.Put("/me/password", s.handleChangeMyPassword)
			r.Get("/me/avatar", s.handleGetMyAvatar)
			r.Put("/me/avatar", s.handleSetMyAvatar)

			// Panel de preceptores: cada handler valida que el curso/alumno sea del preceptor.
			r.Route("/preceptor", func(r chi.Router) {
				r.Get("/courses", s.handlePrecCourses)
				r.Get("/courses/{id}/attendance", s.handlePrecDayAttendance)
				r.Put("/courses/{id}/attendance/{studentId}", s.handlePrecSetAttendance)
				r.Get("/courses/{id}/students", s.handlePrecCourseStudents)
				r.Get("/students/{id}", s.handlePrecStudentProfile)
				r.Get("/students/{id}/attendance", s.handlePrecStudentHistory)
				r.Put("/students/{id}/bracelet", s.handlePrecAssignBracelet)
				r.Delete("/students/{id}/bracelet", s.handlePrecUnlinkBracelet)
				r.Get("/students/{id}/early-departures", s.handlePrecListDepartures)
				r.Post("/students/{id}/early-departures", s.handlePrecCreateDeparture)
				r.Get("/students/{id}/certificates", s.handlePrecListCertificates)
				r.Post("/students/{id}/certificates", s.handlePrecCreateCertificate)
				r.Get("/certificates/{id}/file", s.handlePrecCertificateFile)
				r.Post("/notices", s.handleCreateNotice)
				r.Get("/notices", s.handleMyNotices)
			})

			// Panel de administración: solo cuentas de dirección.
			r.Group(func(r chi.Router) {
				r.Use(s.requireAdmin)
				r.Get("/dashboard/summary", s.handleDashboardSummary)
				r.Get("/notices", s.handleListNotices)
				r.Put("/notices/{id}/read", s.handleReadNotice)
				r.Put("/notices/{id}/status", s.handleSetNoticeStatus)

				r.Group(func(r chi.Router) {
					r.Use(s.requireAdmin)
					r.Get("/accounts", s.handleListAccounts)
					r.Post("/accounts", s.handleCreateAccount)
					r.Put("/accounts/{id}", s.handleUpdateAccount)
					r.Delete("/accounts/{id}", s.handleDeleteAccount)
					r.Put("/accounts/{id}/courses", s.handleSetPreceptorCourses)
					r.Get("/accounts/{id}/avatar", s.handleAccountAvatar)
				})

				r.Get("/settings", s.handleGetSettings)
				r.Put("/settings", s.handleUpdateSettings)

				r.Get("/course-structure", s.handleGetCourseStructure)
				r.Put("/course-structure/{year}", s.handleSetCourseStructure)
				r.Get("/courses", s.handleListCourses)
				r.Post("/courses", s.handleCreateCourse)
				r.Delete("/courses/{id}", s.handleDeleteCourse)
				r.Get("/courses/{id}/workshop-groups", s.handleListWorkshopGroups)
				r.Post("/courses/{id}/workshop-groups", s.handleCreateWorkshopGroup)
				r.Delete("/workshop-groups/{id}", s.handleDeleteWorkshopGroup)
				r.Put("/students/{id}/workshop-group", s.handleSetStudentWorkshopGroup)

				r.Get("/students", s.handleListStudents)
				r.Post("/students", s.handleCreateStudent)
				r.Post("/students/import", s.handleImportStudents)
				r.Get("/students/import/template.xlsx", s.handleImportTemplate)
				r.Put("/students/{id}", s.handleUpdateStudent)
				r.Delete("/students/{id}", s.handleDeleteStudent)
				r.Put("/students/{id}/card", s.handleAssignCard)
				r.Delete("/students/{id}/card", s.handleUnlinkCard)
				r.Get("/cards", s.handleListCards)

				r.Get("/totems", s.handleListTotems)
				r.Post("/totems", s.handleCreateTotem)
				r.Patch("/totems/{id}", s.handleUpdateTotem)
				r.Post("/totems/{id}/revoke", s.handleRevokeTotem)
				r.Post("/totems/{id}/restore", s.handleRestoreTotem)
				r.Post("/totems/{id}/rotate-key", s.handleRotateTotemKey)
				r.Post("/totems/{id}/mode", s.handleSetTotemMode)
				r.Post("/totems/{id}/simulate-scan", s.handleSimulateScan)

				r.Get("/attendance", s.handleListAttendance)
				r.Post("/attendance/manual", s.handleManualAttendance)
				r.Patch("/attendance/{id}", s.handleUpdateAttendance)
				r.Get("/attendance/export.xlsx", s.handleExportXLSX)

				r.Get("/events/stream", s.handleEventStream)
			})
		})
	})

	return r
}

func limitBodySize(limit int64) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Body != nil {
				l := limit
				// Los certificados médicos llevan un archivo (máx. 5 MB, ~6,7 MB en base64).
				if (r.Method == http.MethodPost && strings.HasSuffix(r.URL.Path, "/certificates")) ||
					(r.Method == http.MethodPut && strings.HasSuffix(r.URL.Path, "/me/avatar")) ||
					(r.Method == http.MethodPost && strings.HasSuffix(r.URL.Path, "/students/import")) {
					l = maxCertificateUploadBytes
				}
				r.Body = http.MaxBytesReader(w, r.Body, l)
			}
			next.ServeHTTP(w, r)
		})
	}
}

func (s *Server) requireDeviceAPIKey(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rawKey := strings.TrimSpace(r.Header.Get("X-API-Key"))
		if rawKey == "" {
			authHeader := strings.TrimSpace(r.Header.Get("Authorization"))
			if strings.HasPrefix(strings.ToLower(authHeader), "bearer ") {
				rawKey = strings.TrimSpace(authHeader[7:])
			}
		}
		if rawKey == "" {
			writeErr(w, domain.NewError(401, "Falta la API key del lector."))
			return
		}
		totem, err := s.Store.GetTotemByAPIKey(r.Context(), rawKey)
		if err != nil {
			writeErr(w, domain.NewError(401, "API key de tótem inválida."))
			return
		}
		if totem.IsRevoked {
			writeErr(w, domain.NewError(403, "Este tótem fue revocado por administración."))
			return
		}
		ctx := context.WithValue(r.Context(), ctxTotemKey, *totem)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func (s *Server) requireUserJWT(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		tokenStr := ""
		authHeader := strings.TrimSpace(r.Header.Get("Authorization"))
		if strings.HasPrefix(strings.ToLower(authHeader), "bearer ") {
			tokenStr = strings.TrimSpace(authHeader[7:])
		}
		if tokenStr == "" {
			tokenStr = strings.TrimSpace(r.URL.Query().Get("token"))
		}
		if tokenStr == "" {
			writeErr(w, domain.NewError(401, "Sesión requerida."))
			return
		}
		claims, err := s.JWT.Verify(tokenStr)
		if err != nil {
			writeErr(w, domain.NewError(401, "Sesión expirada o inválida."))
			return
		}
		ctx := context.WithValue(r.Context(), ctxUserKey, claims)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func totemFromCtx(r *http.Request) domain.Totem {
	t, _ := r.Context().Value(ctxTotemKey).(domain.Totem)
	return t
}

func userFromCtx(r *http.Request) *auth.Claims {
	u, _ := r.Context().Value(ctxUserKey).(*auth.Claims)
	return u
}

func decodeJSON(r *http.Request, dst any) error {
	if r.Body == nil {
		return domain.NewError(400, "Cuerpo JSON vacío.")
	}
	dec := json.NewDecoder(r.Body)
	err := dec.Decode(dst)
	if err == nil {
		return nil
	}
	var maxErr *http.MaxBytesError
	if errors.As(err, &maxErr) {
		return domain.NewError(413, "El cuerpo de la petición supera el máximo de 1 MiB.")
	}
	if errors.Is(err, io.EOF) {
		return domain.NewError(400, "Cuerpo JSON vacío.")
	}
	return domain.NewError(400, "JSON mal formado.")
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func writeErr(w http.ResponseWriter, err error) {
	var domErr *domain.DomainError
	if errors.As(err, &domErr) {
		writeJSON(w, domErr.Status, map[string]any{"detail": domErr.Message})
		return
	}
	writeJSON(w, http.StatusInternalServerError, map[string]any{"detail": "Error interno del servidor."})
}
