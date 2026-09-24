package config

import (
	"bufio"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Config holds runtime configuration for the AAM backend.
type Config struct {
	Port              string
	Storage           string
	DatabaseURL       string
	JWTSecret         string
	AutoMigrate       bool
	SeedDemo          bool
	DeviceSyncMax     int
	PairingTimeoutSec int
	CORSOrigins       []string
}

// Load reads configuration from AAM_* environment variables with safe development defaults.
// If a .env file exists (in the working directory or in backend/), its values are loaded
// first; variables already set in the real environment always take precedence.
func Load() Config {
	loadDotEnv(".env", filepath.Join("backend", ".env"))
	return Config{
		Port:              getEnv("AAM_PORT", "8000"),
		Storage:           strings.ToLower(getEnv("AAM_STORAGE", "postgres")),
		DatabaseURL:       getEnv("AAM_DATABASE_URL", "postgres://postgres:postgres@localhost:5432/aam?sslmode=disable"),
		JWTSecret:         getEnv("AAM_JWT_SECRET", "aam-dev-secret-change-in-production-32bytes"),
		AutoMigrate:       getBool("AAM_AUTO_MIGRATE", true),
		SeedDemo:          getBool("AAM_SEED_DEMO", true),
		DeviceSyncMax:     getInt("AAM_DEVICE_SYNC_MAX_BATCH", 200, 1, 1000),
		PairingTimeoutSec: getInt("AAM_PAIRING_TIMEOUT_SEC", 600, 30, 3600),
		CORSOrigins:       splitCSV(getEnv("AAM_CORS_ORIGINS", "*")),
	}
}

// loadDotEnv loads KEY=VALUE pairs from the first existing file in paths.
// Supports comments (#), blank lines, optional "export " prefix and quoted values.
// It never overrides variables that are already set in the environment.
func loadDotEnv(paths ...string) {
	for _, p := range paths {
		f, err := os.Open(p)
		if err != nil {
			continue
		}
		defer f.Close()

		sc := bufio.NewScanner(f)
		for sc.Scan() {
			line := strings.TrimSpace(sc.Text())
			if line == "" || strings.HasPrefix(line, "#") {
				continue
			}
			line = strings.TrimPrefix(line, "export ")
			key, val, ok := strings.Cut(line, "=")
			if !ok {
				continue
			}
			key = strings.TrimSpace(key)
			val = strings.TrimSpace(val)
			if len(val) >= 2 && (val[0] == '"' || val[0] == '\'') && val[len(val)-1] == val[0] {
				val = val[1 : len(val)-1]
			}
			if key == "" {
				continue
			}
			if _, exists := os.LookupEnv(key); !exists {
				_ = os.Setenv(key, val)
			}
		}
		return
	}
}

func getEnv(key, fallback string) string {
	v := strings.TrimSpace(os.Getenv(key))
	if v == "" {
		return fallback
	}
	return v
}

func getBool(key string, fallback bool) bool {
	v := strings.TrimSpace(strings.ToLower(os.Getenv(key)))
	if v == "" {
		return fallback
	}
	return v == "1" || v == "true" || v == "yes" || v == "on"
}

func getInt(key string, fallback, minVal, maxVal int) int {
	v := strings.TrimSpace(os.Getenv(key))
	if v == "" {
		return fallback
	}
	n, err := strconv.Atoi(v)
	if err != nil {
		return fallback
	}
	if n < minVal {
		return minVal
	}
	if n > maxVal {
		return maxVal
	}
	return n
}

func splitCSV(raw string) []string {
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		p = strings.TrimSpace(p)
		if p != "" {
			out = append(out, p)
		}
	}
	if len(out) == 0 {
		return []string{"*"}
	}
	return out
}
