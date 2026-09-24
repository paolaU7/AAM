package store

import (
	"context"
	"time"

	"github.com/aam/backend/internal/domain"
)

type CreateCertificateInput struct {
	StudentID   string
	StartDate   string // YYYY-MM-DD
	EndDate     string // YYYY-MM-DD
	Notes       string
	FileName    string
	ContentType string
	Data        []byte
	UploadedBy  string
}

// PreceptorStore agrega las operaciones del panel de preceptores. Lo implementan el
// store de Supabase y el de memoria; el resto responde 501 desde la API.
type PreceptorStore interface {
	// PreceptorCourseIDs devuelve los cursos asignados a un preceptor.
	PreceptorCourseIDs(ctx context.Context, userID string) ([]string, error)
	// CoursesWithClassesOn indica qué cursos tienen clases el día de la semana dado (1 = lunes).
	// Un curso sin horario cargado se considera con clases de lunes a viernes.
	CoursesWithClassesOn(ctx context.Context, courseIDs []string, weekday int) (map[string]bool, error)

	// DayAttendance devuelve todos los alumnos activos del curso con su situación en la fecha.
	DayAttendance(ctx context.Context, courseID, date string) (domain.DayAttendance, error)
	// SetDayAttendance fija el estado de un alumno en la fecha. Si el registro vino de un
	// tótem se conserva (hora y tótem) y queda marcado como corregido por userID.
	SetDayAttendance(ctx context.Context, studentID, date, status, userID string) (domain.DayAttendanceRow, error)

	StudentProfile(ctx context.Context, studentID string, statsFrom time.Time) (domain.StudentProfile, error)
	StudentAttendanceHistory(ctx context.Context, studentID string, from time.Time) ([]domain.AttendanceRecord, error)

	ListEarlyDepartures(ctx context.Context, studentID string) ([]domain.EarlyDeparture, error)
	CreateEarlyDeparture(ctx context.Context, studentID string, at time.Time, reason, userID string) (domain.EarlyDeparture, error)

	ListCertificates(ctx context.Context, studentID string) ([]domain.MedicalCertificate, error)
	CreateCertificate(ctx context.Context, in CreateCertificateInput) (domain.MedicalCertificate, error)
	GetCertificateFile(ctx context.Context, certificateID string) (domain.CertificateFile, error)
}
