package store

import (
	"context"
	"time"

	"github.com/aam/backend/internal/domain"
)

type CreateStudentInput struct {
	FirstName string
	LastName  string
	DNI       string
	CourseID  string
}

type UpdateStudentInput struct {
	FirstName string
	LastName  string
	DNI       string
	CourseID  string
	IsActive  bool
}

type CreateCourseInput struct {
	Name                 string
	Shift                string
	YearLevel            int
	Division             string
	StartTime            string
	LateToleranceMinutes int
}

type CreateUserInput struct {
	Username string
	FullName string
	Password string
	Role     string // domain.RoleAdmin (dirección) o domain.RoleOperator (preceptor)
}

type UpdateUserInput struct {
	Username string
	FullName string
	IsActive bool
	Password string // vacío = no cambia
}

type ManualAttendanceInput struct {
	StudentID      string
	Status         string
	EntryTimestamp time.Time
	Note           string
	RecordedBy     string
}

type AttendanceFilter struct {
	Date     string
	CourseID string
	TotemID  string
	Status   string
	Source   string
	Search   string
}

// Repository defines all persistence operations for AAM.
type Repository interface {
	Migrate(ctx context.Context) error
	SeedDemo(ctx context.Context) error

	// Auth
	GetUserByEmail(ctx context.Context, email string) (*domain.User, error)
	GetUserByID(ctx context.Context, id string) (*domain.User, error)

	// Cuentas (dirección y preceptores)
	ListAccounts(ctx context.Context) ([]domain.Account, error)
	CreateAccount(ctx context.Context, in CreateUserInput) (domain.Account, error)
	UpdateAccount(ctx context.Context, id string, in UpdateUserInput) (domain.Account, error)
	DeleteAccount(ctx context.Context, id string) error
	// SetPreceptorCourses reemplaza los cursos asignados a un preceptor.
	SetPreceptorCourses(ctx context.Context, preceptorID string, courseIDs []string) (domain.Account, error)

	// Settings
	GetSchoolConfig(ctx context.Context) (domain.SchoolConfig, error)
	UpdateSchoolConfig(ctx context.Context, cfg domain.SchoolConfig) (domain.SchoolConfig, error)

	// Estructura de cursos: divisiones por año. Los años sin configurar valen MinDivisions.
	ListDivisionCounts(ctx context.Context) (map[int]int, error)
	// SetDivisionCount cambia las divisiones de un año. Si se reduce, falla cuando existen
	// cursos en las divisiones que se quitarían (no se borra nada automáticamente).
	SetDivisionCount(ctx context.Context, year, divisions int) error

	// Courses
	ListCourses(ctx context.Context) ([]domain.Course, error)
	CreateCourse(ctx context.Context, in CreateCourseInput) (domain.Course, error)
	DeleteCourse(ctx context.Context, id string) error

	// Students & NFC cards
	ListStudents(ctx context.Context, courseID, search string, onlyUnpaired bool) ([]domain.Student, error)
	GetStudentByID(ctx context.Context, id string) (*domain.Student, error)
	CreateStudent(ctx context.Context, in CreateStudentInput) (domain.Student, error)
	UpdateStudent(ctx context.Context, id string, in UpdateStudentInput) (domain.Student, error)
	DeleteStudent(ctx context.Context, id string) error

	// Grupos de taller por curso. Las letras son consecutivas (A, B, C...): se crea
	// siempre la siguiente y solo se puede eliminar la última.
	ListWorkshopGroups(ctx context.Context, courseID string) ([]domain.WorkshopGroup, error)
	CreateWorkshopGroup(ctx context.Context, courseID string) (domain.WorkshopGroup, error)
	DeleteWorkshopGroup(ctx context.Context, groupID string) error
	// SetStudentWorkshopGroup asigna (o con groupID vacío, quita) el grupo de un alumno.
	SetStudentWorkshopGroup(ctx context.Context, studentID, groupID string) (domain.Student, error)

	FindCardOwner(ctx context.Context, uid string) (*domain.CardOwner, error)
	AssignCard(ctx context.Context, studentID, uid, assignedBy string, forceReassign bool) (domain.Student, error)
	UnlinkCard(ctx context.Context, studentID string) error
	ListCards(ctx context.Context) ([]domain.NFCCard, error)

	// Totems
	ListTotems(ctx context.Context) ([]domain.Totem, error)
	GetTotemByID(ctx context.Context, id string) (*domain.Totem, error)
	// GetTotemByAPIKey resolves a reader by the raw API key it presents (each store
	// decides how keys are persisted: hashed for AAM's own schema, plain where required).
	GetTotemByAPIKey(ctx context.Context, rawKey string) (*domain.Totem, error)
	CreateTotem(ctx context.Context, name, location string) (domain.CreatedTotem, error)
	UpdateTotem(ctx context.Context, id, name, location string) (domain.Totem, error)
	SetTotemRevoked(ctx context.Context, id string, revoked bool) (domain.Totem, error)
	RotateTotemKey(ctx context.Context, id string) (domain.CreatedTotem, error)
	TouchTotem(ctx context.Context, id string, seenAt time.Time) error

	// Attendance & Device ingestion
	IngestDeviceReading(ctx context.Context, in domain.DeviceReadingInput) (domain.DeviceIngestResult, error)
	ListAttendance(ctx context.Context, filter AttendanceFilter) ([]domain.AttendanceRecord, error)
	RecordManualAttendance(ctx context.Context, in ManualAttendanceInput) (domain.AttendanceRecord, error)
	UpdateAttendanceStatus(ctx context.Context, id, status, note string) (domain.AttendanceRecord, error)
	GetDashboardSummary(ctx context.Context, dateStr string) (domain.DashboardSummary, error)
}
