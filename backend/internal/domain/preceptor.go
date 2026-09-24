package domain

import "time"

// Tipos del panel de preceptores.

// DayAttendanceRow es la situación de un alumno en un día: su registro (si existe) o
// "ausente" sin registro.
type DayAttendanceRow struct {
	StudentID         string     `json:"student_id"`
	FirstName         string     `json:"first_name"`
	LastName          string     `json:"last_name"`
	DNI               string     `json:"dni"`
	WorkshopGroupName string     `json:"workshop_group_name"`
	HasBracelet       bool       `json:"has_bracelet"`
	RecordID          *string    `json:"record_id"`
	Status            string     `json:"status"` // present | late | absent | absent_with_presence | non_computable_absence
	Source            string     `json:"source"` // nfc | dni | manual | qr | "" (sin registro)
	EntryTimestamp    *time.Time `json:"entry_timestamp"`
	// Automatic: lo registró un tótem y nadie lo modificó.
	Automatic bool `json:"automatic"`
	// ModifiedBy: nombre del preceptor que cargó o corrigió el registro (vacío si fue automático).
	ModifiedBy       string     `json:"modified_by"`
	EarlyDepartureAt *time.Time `json:"early_departure_at"`
}

// DayAttendance resume la asistencia de un curso en una fecha.
type DayAttendance struct {
	CourseID   string             `json:"course_id"`
	CourseName string             `json:"course_name"`
	Date       string             `json:"date"`
	Total      int                `json:"total"`
	Present    int                `json:"present"`
	Late       int                `json:"late"`
	Absent     int                `json:"absent"`
	Rows       []DayAttendanceRow `json:"students"`
}

// Summarize recalcula los totales a partir de las filas.
// Presente/tarde se cuentan como tales; todo lo demás (incluido sin registro) es ausente.
func (d *DayAttendance) Summarize() {
	d.Total, d.Present, d.Late, d.Absent = len(d.Rows), 0, 0, 0
	for _, r := range d.Rows {
		switch r.Status {
		case StatusPresent:
			d.Present++
		case StatusLate:
			d.Late++
		default:
			d.Absent++
		}
	}
}

// PreceptorCourse es un curso asignado al preceptor, con la asistencia del día.
type PreceptorCourse struct {
	Course
	HasClassesToday bool `json:"has_classes_today"`
	TodayPresent    int  `json:"today_present"`
	TodayLate       int  `json:"today_late"`
	TodayAbsent     int  `json:"today_absent"`
}

// AttendanceStats cuenta registros de un alumno en un período.
type AttendanceStats struct {
	FromDate string `json:"from_date"`
	Present  int    `json:"present"`
	Late     int    `json:"late"`
	Absent   int    `json:"absent"`
}

// StudentProfile es la ficha del alumno para el preceptor.
type StudentProfile struct {
	Student
	BirthDate       *string         `json:"birth_date"`
	IsRepeating     bool            `json:"is_repeating"`
	Stats           AttendanceStats `json:"stats"`
	EarlyDepartures int             `json:"early_departures_count"`
	Certificates    int             `json:"certificates_count"`
}

// EarlyDeparture es un retiro anticipado (tabla early_departures).
type EarlyDeparture struct {
	ID            string    `json:"id"`
	Date          string    `json:"date"`
	DepartureTime time.Time `json:"departure_time"`
	Reason        string    `json:"reason"`
	RegisteredBy  string    `json:"registered_by"`
	CreatedAt     time.Time `json:"created_at"`
}

// MedicalCertificate es un certificado médico de un alumno.
type MedicalCertificate struct {
	ID          string    `json:"id"`
	StudentID   string    `json:"student_id"`
	StartDate   string    `json:"start_date"`
	EndDate     string    `json:"end_date"`
	Notes       string    `json:"notes"`
	FileName    string    `json:"file_name"`
	ContentType string    `json:"content_type"`
	HasFile     bool      `json:"has_file"`
	UploadedBy  string    `json:"uploaded_by"`
	CreatedAt   time.Time `json:"created_at"`
}

// CertificateFile es el archivo adjunto de un certificado.
type CertificateFile struct {
	StudentID   string
	FileName    string
	ContentType string
	Data        []byte
}

// MaxCertificateFileBytes limita el tamaño del archivo de un certificado (5 MB).
const MaxCertificateFileBytes = 5 << 20
