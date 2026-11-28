package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/aam/backend/internal/api"
	"github.com/aam/backend/internal/auth"
	"github.com/aam/backend/internal/config"
	"github.com/aam/backend/internal/realtime"
	"github.com/aam/backend/internal/store"
	"github.com/jackc/pgx/v5/pgxpool"
)

func main() {
	cfg := config.Load()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	var (
		repo store.Repository
		pool *pgxpool.Pool
	)

	if cfg.Storage == "memory" {
		log.Println("[AAM] Usando almacenamiento en memoria (AAM_STORAGE=memory)")
		repo = store.NewMemoryStore()
	} else {
		var err error
		pool, err = pgxpool.New(ctx, cfg.DatabaseURL)
		if err != nil {
			log.Fatalf("[AAM] Error creando pool PostgreSQL: %v", err)
		}
		if err := pool.Ping(ctx); err != nil {
			log.Fatalf("[AAM] No se pudo conectar a PostgreSQL (%s): %v", maskDSN(cfg.DatabaseURL), err)
		}
		defer pool.Close()
		if cfg.Storage == "supabase" {
			log.Printf("[AAM] Usando el esquema existente de Supabase (%s)", maskDSN(cfg.DatabaseURL))
			repo = store.NewSupabaseStore(pool)
		} else {
			repo = store.NewPostgresStore(pool)
		}
	}

	if cfg.AutoMigrate {
		if err := repo.Migrate(ctx); err != nil {
			log.Fatalf("[AAM] Error aplicando migraciones: %v", err)
		}
	}
	if cfg.SeedDemo && cfg.Storage == "supabase" {
		log.Println("[AAM] AAM_SEED_DEMO ignorado: la base de Supabase tiene datos reales.")
	} else if cfg.SeedDemo {
		if err := repo.SeedDemo(ctx); err != nil {
			log.Fatalf("[AAM] Error cargando datos demo: %v", err)
		}
	}

	pairingTimeout := time.Duration(cfg.PairingTimeoutSec) * time.Second
	if sc, err := repo.GetSchoolConfig(ctx); err == nil && sc.PairingTimeoutSeconds > 0 {
		pairingTimeout = time.Duration(sc.PairingTimeoutSeconds) * time.Second
	}

	hub := realtime.NewHub(pairingTimeout)
	jwtMgr := auth.NewManager(cfg.JWTSecret, 24*time.Hour)
	srv := api.NewServer(repo, hub, jwtMgr, cfg.DeviceSyncMax, cfg.CORSOrigins)

	httpSrv := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           srv.Router(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		log.Printf("[AAM] Backend escuchando en http://localhost:%s", cfg.Port)
		log.Printf("[AAM] Endpoints lector ESP32: /device/health, /device/status, /device/attendance, /device/sync")
		if cfg.SeedDemo && cfg.Storage != "supabase" {
			log.Printf("[AAM] Demo login admin: admin@aam.edu.ar / admin123 | preceptor: preceptor@aam.edu.ar / preceptor123")
			log.Printf("[AAM] Demo API Keys totems: %s | %s", store.DemoTotemHallKey, store.DemoTotemTallerKey)
		}
		if err := httpSrv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("[AAM] Error HTTP server: %v", err)
		}
	}()

	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit

	log.Println("[AAM] Apagando servidor...")
	shutdownCtx, shutdownCancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer shutdownCancel()
	_ = httpSrv.Shutdown(shutdownCtx)
}

// maskDSN oculta la contraseña de una URL de conexión antes de loguearla.
func maskDSN(dsn string) string {
	u, err := url.Parse(dsn)
	if err != nil || u.User == nil {
		return "(url de conexión)"
	}
	if _, has := u.User.Password(); has {
		u.User = url.UserPassword(u.User.Username(), "****")
	}
	return u.Redacted()
}
