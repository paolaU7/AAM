package domain

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"math/big"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/oklog/ulid/v2"
)

// SchoolTZ represents Argentina standard time (UTC-3), used for attendance date and shift calculations.
var SchoolTZ = time.FixedZone("ART", -3*3600)

var (
	hexUIDRegex = regexp.MustCompile(`^[0-9A-F]+$`)
	dniRegex    = regexp.MustCompile(`^\d{6,10}$`)
	hhmmRegex   = regexp.MustCompile(`^([01]\d|2[0-3]):([0-5]\d)$`)
	minValidTS  = time.Date(2024, 1, 1, 0, 0, 0, 0, time.UTC)
)

// ValidateULID checks that id is a canonical 26-character ULID.
func ValidateULID(id string) error {
	id = strings.TrimSpace(id)
	if id == "" {
		return NewError(400, "El campo id/record_id es obligatorio.")
	}
	if _, err := ulid.ParseStrict(id); err != nil {
		return Errorf(400, "ULID inválido: %q.", id)
	}
	return nil
}

// GenerateULID creates a monotonic-random ULID stamped with ts.
func GenerateULID(ts time.Time) string {
	entropy := ulid.Monotonic(rand.Reader, 0)
	return ulid.MustNew(ulid.Timestamp(ts), entropy).String()
}

// GenerateUUID generates a random UUID v4 string using crypto/rand.
func GenerateUUID() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x",
		b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

// GenerateAPIKey creates a new totem API key, its non-sensitive display prefix, and SHA-256 hash.
func GenerateAPIKey() (raw, prefix, hash string) {
	var b [16]byte
	_, _ = rand.Read(b[:])
	raw = "aam_" + hex.EncodeToString(b[:])
	prefix = raw[:12]
	hash = HashAPIKey(raw)
	return raw, prefix, hash
}

// HashAPIKey returns the SHA-256 hex digest of an API key.
func HashAPIKey(raw string) string {
	sum := sha256.Sum256([]byte(strings.TrimSpace(raw)))
	return hex.EncodeToString(sum[:])
}

// NormalizeNFCUID validates and canonicalizes NFC wristband UIDs (4 or 7 bytes hex).
func NormalizeNFCUID(raw string) (string, error) {
	cleaned := strings.ToUpper(strings.TrimSpace(raw))
	cleaned = strings.NewReplacer(":", "", "-", "", " ", "").Replace(cleaned)
	if cleaned == "" {
		return "", NewError(400, "El UID NFC no puede estar vacío.")
	}
	if !hexUIDRegex.MatchString(cleaned) {
		return "", NewError(400, "El UID NFC debe contener solo dígitos hexadecimales.")
	}
	switch len(cleaned) {
	case 8, 14:
		return cleaned, nil
	case 20:
		return "", NewError(400, "UID de 10 bytes no soportado; usá pulseras NFC de 4 o 7 bytes.")
	default:
		return "", Errorf(400, "Longitud de UID inválida (%d caracteres hex); se aceptan 8 (4 bytes) o 14 (7 bytes).", len(cleaned))
	}
}

// NormalizeDNI cleans dots/spaces and checks DNI format.
func NormalizeDNI(raw string) (string, error) {
	cleaned := strings.NewReplacer(".", "", "-", "", " ", "").Replace(strings.TrimSpace(raw))
	if !dniRegex.MatchString(cleaned) {
		return "", NewError(400, "El DNI debe tener entre 6 y 10 dígitos numéricos.")
	}
	return cleaned, nil
}

// ValidateHHMM validates a 24h "HH:MM" time string.
func ValidateHHMM(raw string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if !hhmmRegex.MatchString(trimmed) {
		return "", NewError(400, "El horario debe tener formato HH:MM (ej. 07:30).")
	}
	return trimmed, nil
}

// ParseFlexibleTimestamp parses ISO-8601 timestamps with timezone or interprets naive ones in SchoolTZ.
func ParseFlexibleTimestamp(raw string) (time.Time, error) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return time.Time{}, NewError(400, "Marca temporal vacía.")
	}
	layouts := []string{
		time.RFC3339Nano,
		time.RFC3339,
		"2006-01-02T15:04:05",
		"2006-01-02 15:04:05",
	}
	for i, layout := range layouts {
		if i < 2 {
			if t, err := time.Parse(layout, s); err == nil {
				return t.UTC(), nil
			}
		} else {
			if t, err := time.ParseInLocation(layout, s, SchoolTZ); err == nil {
				return t.UTC(), nil
			}
		}
	}
	return time.Time{}, Errorf(400, "Formato de fecha/hora inválido: %q.", raw)
}

// ValidateReadingTimestamp checks the reader contract time boundaries.
func ValidateReadingTimestamp(ts, now time.Time) error {
	if ts.Before(minValidTS) {
		return NewError(400, "Marca temporal anterior al 01/01/2024 (reloj del lector sin sincronizar).")
	}
	if ts.After(now.Add(5 * time.Minute)) {
		return NewError(400, "Marca temporal en el futuro (más de 5 minutos adelante).")
	}
	if ts.Before(now.Add(-365 * 24 * time.Hour)) {
		return NewError(400, "Marca temporal con más de 365 días de antigüedad.")
	}
	return nil
}

// ComputeAttendanceStatus derives attendance status in SchoolTZ from the course start time.
func ComputeAttendanceStatus(entry time.Time, startHHMM string, lateToleranceMin, absentAfterMin int) string {
	local := entry.In(SchoolTZ)
	parts := strings.Split(startHHMM, ":")
	if len(parts) != 2 {
		return StatusPresent
	}
	h, err1 := strconv.Atoi(parts[0])
	m, err2 := strconv.Atoi(parts[1])
	if err1 != nil || err2 != nil {
		return StatusPresent
	}
	start := time.Date(local.Year(), local.Month(), local.Day(), h, m, 0, 0, SchoolTZ)
	diffMin := int(local.Sub(start).Minutes())
	if diffMin <= lateToleranceMin {
		return StatusPresent
	}
	if absentAfterMin > 0 && diffMin > absentAfterMin {
		return StatusAbsentWithPresence
	}
	return StatusLate
}

// AttendanceDateString returns YYYY-MM-DD in SchoolTZ.
func AttendanceDateString(ts time.Time) string {
	return ts.In(SchoolTZ).Format("2006-01-02")
}

// IsValidAttendanceStatus checks manual/API status strings.
func IsValidAttendanceStatus(status string) bool {
	switch status {
	case StatusPresent, StatusLate, StatusAbsentWithPresence, StatusAbsent:
		return true
	default:
		return false
	}
}

// RandomHex generates n random uppercase hex bytes (for test helpers or simulation).
func RandomHex(byteLen int) string {
	const digits = "0123456789ABCDEF"
	out := make([]byte, byteLen*2)
	for i := range out {
		n, _ := rand.Int(rand.Reader, big.NewInt(16))
		out[i] = digits[n.Int64()]
	}
	return string(out)
}

// CourseName arma el nombre del curso a partir de año y división: (1, 1) -> "1ro 1ra".
func CourseName(year, division int) string {
	return fmt.Sprintf("%d%s %d%s", year, yearSuffix(year), division, divisionSuffix(division))
}

func yearSuffix(n int) string {
	switch n {
	case 1, 3:
		return "ro"
	case 2:
		return "do"
	case 7:
		return "mo"
	default:
		return "to"
	}
}

func divisionSuffix(n int) string {
	switch n {
	case 1, 3:
		return "ra"
	case 2:
		return "da"
	case 4, 5, 6:
		return "ta"
	case 7, 10:
		return "ma"
	case 9:
		return "na"
	default: // 8, 11, 12...
		return "va"
	}
}

var usernameRegex = regexp.MustCompile(`^[a-zA-Z0-9._@-]{3,60}$`)

// ValidateUsername normaliza y valida un nombre de usuario de inicio de sesión.
func ValidateUsername(raw string) (string, error) {
	u := strings.ToLower(strings.TrimSpace(raw))
	if !usernameRegex.MatchString(u) {
		return "", NewError(400, "El usuario debe tener entre 3 y 60 caracteres, sin espacios (letras, números, punto, guion o @).")
	}
	return u, nil
}

// ValidatePassword exige una longitud mínima razonable.
func ValidatePassword(p string) error {
	if len(p) < 8 {
		return NewError(400, "La contraseña debe tener al menos 8 caracteres.")
	}
	return nil
}
