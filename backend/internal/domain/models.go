package domain

import (
	"fmt"
	"time"
)

// DomainError carries a user-facing error message and explicit HTTP status code.
type DomainError struct {
	Status  int
	Message string
}

func (e *DomainError) Error() string {
	return e.Message
}

// NewError builds a DomainError with status and message.
func NewError(status int, msg string) *DomainError {
	return &DomainError{Status: status, Message: msg}
}

// Errorf formats a DomainError with HTTP 400 Bad Request by default.
func Errorf(status int, format string, args ...any) *DomainError {
	return &DomainError{Status: status, Message: fmt.Sprintf(format, args...)}
}

const (
	RoleAdmin    = "admin"
	RoleOperator = "operator"

	StatusPresent            = "present"
	StatusLate               = "late"
	StatusAbsentWithPresence = "absent_with_presence"
	StatusAbsent             = "absent"

	SourceNFC    = "nfc"
	SourceDNI    = "dni"
	SourceManual = "manual"
)

type User struct {
	ID           string    `json:"id"`
	Email        string    `json:"email"`
	PasswordHash string    `json:"-"`
	FullName     string    `json:"full_name"`
	Role         string    `json:"role"`
	IsActive     bool      `json:"is_active"`
	CreatedAt    time.Time `json:"created_at"`
}

type SchoolConfig struct {
	InstitutionName       string    `json:"institution_name"`
	DefaultStartTime      string    `json:"default_start_time"`
	LateToleranceMinutes  int       `json:"late_tolerance_minutes"`
	AbsentAfterMinutes    int       `json:"absent_after_minutes"`
	PairingTimeoutSeconds int       `json:"pairing_timeout_seconds"`
	UpdatedAt             time.Time `json:"updated_at"`
}

type Course struct {
	ID                   string    `json:"id"`
	Name                 string    `json:"name"`
	Shift                string    `json:"shift"`
	YearLevel            int       `json:"year_level"`
	Division             string    `json:"division"`
	StartTime            string    `json:"start_time"`
	LateToleranceMinutes int       `json:"late_tolerance_minutes"`
	StudentCount         int       `json:"student_count"`
	PairedCount          int       `json:"paired_count"`
	WorkshopGroupCount   int       `json:"workshop_group_count"`
	IsActive             bool      `json:"is_active"`
	CreatedAt            time.Time `json:"created_at"`
}

type Student struct {
	ID         string  `json:"id"`
	FirstName  string  `json:"first_name"`
	LastName   string  `json:"last_name"`
	DNI        string  `json:"dni"`
	CourseID   string  `json:"course_id"`
	CourseName string  `json:"course_name"`
	NfcUID     *string `json:"nfc_uid"`
	// Grupo de taller (opcional, como máximo uno y siempre de su propio curso).
	WorkshopGroupID   *string   `json:"workshop_group_id"`
	WorkshopGroupName string    `json:"workshop_group_name"`
	IsActive          bool      `json:"is_active"`
	CreatedAt         time.Time `json:"created_at"`
}

func (s Student) FullName() string {
	return s.FirstName + " " + s.LastName
}

type NFCCard struct {
	ID          string    `json:"id"`
	NfcUID      string    `json:"nfc_uid"`
	StudentID   string    `json:"student_id"`
	StudentName string    `json:"student_name"`
	StudentDNI  string    `json:"student_dni"`
	CourseName  string    `json:"course_name"`
	AssignedBy  string    `json:"assigned_by"`
	AssignedAt  time.Time `json:"assigned_at"`
}

type Totem struct {
	ID             string     `json:"id"`
	Name           string     `json:"name"`
	Location       string     `json:"location"`
	APIKeyHash     string     `json:"-"`
	APIKeyPrefix   string     `json:"api_key_prefix"`
	IsRevoked      bool       `json:"is_revoked"`
	LastSeenAt     *time.Time `json:"last_seen_at"`
	Online         bool       `json:"online"`
	Mode           string     `json:"mode"`
	TimeoutSeconds int        `json:"timeout_seconds"`
	TodayScans     int        `json:"today_scans"`
	CreatedAt      time.Time  `json:"created_at"`
}

type CreatedTotem struct {
	Totem  Totem  `json:"totem"`
	APIKey string `json:"api_key"`
}

type AttendanceRecord struct {
	ID             string    `json:"id"`
	StudentID      string    `json:"student_id"`
	StudentName    string    `json:"student_name"`
	StudentDNI     string    `json:"student_dni"`
	CourseID       string    `json:"course_id"`
	CourseName     string    `json:"course_name"`
	TotemID        *string   `json:"totem_id"`
	TotemName      string    `json:"totem_name"`
	Status         string    `json:"status"`
	Source         string    `json:"source"`
	EntryTimestamp time.Time `json:"entry_timestamp"`
	AttendanceDate string    `json:"attendance_date"`
	Note           string    `json:"note"`
	RecordedBy     *string   `json:"recorded_by,omitempty"`
	// RecordedByName: quién cargó o corrigió el registro a mano (vacío si fue automático).
	RecordedByName string    `json:"recorded_by_name"`
	CreatedAt      time.Time `json:"created_at"`
}

type CourseAttendanceStat struct {
	CourseID   string `json:"course_id"`
	CourseName string `json:"course_name"`
	Total      int    `json:"total"`
	Present    int    `json:"present"`
	Late       int    `json:"late"`
	Absent     int    `json:"absent"`
}

type DashboardSummary struct {
	Date            string                 `json:"date"`
	TotalStudents   int                    `json:"total_students"`
	PairedStudents  int                    `json:"paired_students"`
	PresentCount    int                    `json:"present_count"`
	LateCount       int                    `json:"late_count"`
	AbsentCount     int                    `json:"absent_count"`
	TotalTotems     int                    `json:"total_totems"`
	OnlineTotems    int                    `json:"online_totems"`
	PairingTotems   int                    `json:"pairing_totems"`
	CourseBreakdown []CourseAttendanceStat `json:"course_breakdown"`
	RecentRecords   []AttendanceRecord     `json:"recent_records"`
}

type CardOwner struct {
	StudentID   string `json:"student_id"`
	StudentName string `json:"student_name"`
	DNI         string `json:"dni"`
	CourseName  string `json:"course_name"`
}

type DeviceReadingInput struct {
	ID             string
	TagUID         string
	DNI            string
	TotemID        string
	EntryTimestamp time.Time
}

type DeviceIngestResult struct {
	ID                string
	Stored            bool
	AlreadyRegistered bool
	Status            string
	StudentName       string
	Record            *AttendanceRecord
}

type SyncRejection struct {
	ID     string `json:"id"`
	Reason string `json:"reason"`
}

type BatchSyncResult struct {
	Accepted   []string        `json:"accepted"`
	Duplicated []string        `json:"duplicated"`
	Rejected   []SyncRejection `json:"rejected"`
}

// Account es una cuenta de usuario del panel (dirección o preceptor).
// Username es el nombre con el que se inicia sesión (columna email en la base).
type Account struct {
	ID        string    `json:"id"`
	Username  string    `json:"username"`
	FullName  string    `json:"full_name"`
	Role      string    `json:"role"`
	IsActive  bool      `json:"is_active"`
	CourseIDs []string  `json:"course_ids"`
	HasAvatar bool      `json:"has_avatar"`
	CreatedAt time.Time `json:"created_at"`
}

// Estructura de cursos: cuántas divisiones tiene cada año (los 7 años son fijos).
const (
	SchoolYears  = 7
	MinDivisions = 3
	MaxDivisions = 15
)

// YearDivisions es la cantidad de divisiones configurada para un año.
type YearDivisions struct {
	Year      int `json:"year"`
	Divisions int `json:"divisions"`
}

// WorkshopGroup es un grupo de taller dentro de un curso. Label es la letra ("A", "B"...)
// y Name el nombre para mostrar ("Taller A").
type WorkshopGroup struct {
	ID           string    `json:"id"`
	CourseID     string    `json:"course_id"`
	Label        string    `json:"label"`
	Name         string    `json:"name"`
	StudentCount int       `json:"student_count"`
	CreatedAt    time.Time `json:"created_at"`
}

// MaxWorkshopGroups es la cantidad máxima de grupos por curso (letras A a Z).
const MaxWorkshopGroups = 26

// WorkshopGroupName devuelve el nombre visible de un grupo a partir de su letra.
func WorkshopGroupName(label string) string { return "Taller " + label }

// NextWorkshopLabel devuelve la letra que sigue a las existentes (A, B, C...).
func NextWorkshopLabel(existing int) (string, error) {
	if existing >= MaxWorkshopGroups {
		return "", NewError(409, "El curso ya tiene el máximo de grupos de taller (A a Z).")
	}
	return string(rune('A' + existing)), nil
}
