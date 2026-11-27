package store

import (
	"context"
	"time"

	"golang.org/x/crypto/bcrypt"
)

// DemoSeedData provides deterministic IDs, users, courses, students, NFC cards, and totems.
type demoUser struct {
	ID       string
	Email    string
	Password string
	FullName string
	Role     string
}

type demoCourse struct {
	ID        string
	Name      string
	Shift     string
	YearLevel int
	Division  string
	StartTime string
	TolMin    int
}

type demoStudent struct {
	ID        string
	FirstName string
	LastName  string
	DNI       string
	CourseID  string
	CardUID   string
}

type demoTotem struct {
	ID       string
	Name     string
	Location string
	RawKey   string
}

const (
	DemoTotemHallKey   = "aam_dev_totem_hall_01"
	DemoTotemTallerKey = "aam_dev_totem_taller_02"
)

var demoUsers = []demoUser{
	{
		ID:       "00000000-0000-0000-0000-000000000001",
		Email:    "admin@aam.edu.ar",
		Password: "admin123",
		FullName: "Dirección AAM",
		Role:     "admin",
	},
	{
		ID:       "00000000-0000-0000-0000-000000000002",
		Email:    "preceptor@aam.edu.ar",
		Password: "preceptor123",
		FullName: "Ana Preceptora",
		Role:     "operator",
	},
}

var demoCourses = []demoCourse{
	{ID: "10000000-0000-0000-0000-000000000001", Name: "4° 1° Programación", Shift: "morning", YearLevel: 4, Division: "1", StartTime: "07:30", TolMin: 15},
	{ID: "10000000-0000-0000-0000-000000000002", Name: "5° 2° Electrónica", Shift: "morning", YearLevel: 5, Division: "2", StartTime: "07:30", TolMin: 15},
	{ID: "10000000-0000-0000-0000-000000000003", Name: "6° 1° Informática", Shift: "afternoon", YearLevel: 6, Division: "1", StartTime: "13:15", TolMin: 15},
}

var demoStudents = []demoStudent{
	{ID: "20000000-0000-0000-0000-000000000001", FirstName: "Mateo", LastName: "Benítez", DNI: "47100201", CourseID: "10000000-0000-0000-0000-000000000001", CardUID: "04A1B2C3"},
	{ID: "20000000-0000-0000-0000-000000000002", FirstName: "Valentina", LastName: "Rojas", DNI: "47100202", CourseID: "10000000-0000-0000-0000-000000000001", CardUID: "04A1B2C4"},
	{ID: "20000000-0000-0000-0000-000000000003", FirstName: "Lucas", LastName: "Peralta", DNI: "47100203", CourseID: "10000000-0000-0000-0000-000000000001", CardUID: "04112233445566"},
	{ID: "20000000-0000-0000-0000-000000000004", FirstName: "Camila", LastName: "Sosa", DNI: "47100204", CourseID: "10000000-0000-0000-0000-000000000001", CardUID: ""},
	{ID: "20000000-0000-0000-0000-000000000005", FirstName: "Thiago", LastName: "Medina", DNI: "47100205", CourseID: "10000000-0000-0000-0000-000000000001", CardUID: ""},
	{ID: "20000000-0000-0000-0000-000000000006", FirstName: "Sofía", LastName: "Acosta", DNI: "46200301", CourseID: "10000000-0000-0000-0000-000000000002", CardUID: "04D5E6F7"},
	{ID: "20000000-0000-0000-0000-000000000007", FirstName: "Julián", LastName: "Herrera", DNI: "46200302", CourseID: "10000000-0000-0000-0000-000000000002", CardUID: "04D5E6F8"},
	{ID: "20000000-0000-0000-0000-000000000008", FirstName: "Martina", LastName: "Gutiérrez", DNI: "46200303", CourseID: "10000000-0000-0000-0000-000000000002", CardUID: ""},
	{ID: "20000000-0000-0000-0000-000000000009", FirstName: "Bruno", LastName: "Álvarez", DNI: "46200304", CourseID: "10000000-0000-0000-0000-000000000002", CardUID: ""},
	{ID: "20000000-0000-0000-0000-000000000010", FirstName: "Mía", LastName: "Cardozo", DNI: "45300401", CourseID: "10000000-0000-0000-0000-000000000003", CardUID: "04F1F2F3"},
	{ID: "20000000-0000-0000-0000-000000000011", FirstName: "Joaquín", LastName: "Navarro", DNI: "45300402", CourseID: "10000000-0000-0000-0000-000000000003", CardUID: ""},
	{ID: "20000000-0000-0000-0000-000000000012", FirstName: "Lucía", LastName: "Molina", DNI: "45300403", CourseID: "10000000-0000-0000-0000-000000000003", CardUID: ""},
}

var demoTotems = []demoTotem{
	{
		ID:       "30000000-0000-0000-0000-000000000001",
		Name:     "Tótem Hall Principal",
		Location: "Ingreso Planta Baja",
		RawKey:   DemoTotemHallKey,
	},
	{
		ID:       "30000000-0000-0000-0000-000000000002",
		Name:     "Tótem Laboratorio Taller",
		Location: "Pabellón Talleres - Aula 12",
		RawKey:   DemoTotemTallerKey,
	},
}

func hashPassword(plain string) string {
	b, _ := bcrypt.GenerateFromPassword([]byte(plain), bcrypt.MinCost)
	return string(b)
}

func seedSampleDates(now time.Time) []struct {
	StudentID string
	TotemID   string
	Status    string
	Source    string
	Minutes   int
} {
	_ = now
	return []struct {
		StudentID string
		TotemID   string
		Status    string
		Source    string
		Minutes   int
	}{
		{StudentID: "20000000-0000-0000-0000-000000000001", TotemID: "30000000-0000-0000-0000-000000000001", Status: "present", Source: "nfc", Minutes: -5},
		{StudentID: "20000000-0000-0000-0000-000000000002", TotemID: "30000000-0000-0000-0000-000000000001", Status: "late", Source: "nfc", Minutes: 22},
		{StudentID: "20000000-0000-0000-0000-000000000006", TotemID: "30000000-0000-0000-0000-000000000002", Status: "present", Source: "dni", Minutes: -2},
		{StudentID: "20000000-0000-0000-0000-000000000010", TotemID: "30000000-0000-0000-0000-000000000001", Status: "present", Source: "nfc", Minutes: -10},
	}
}

var _ = context.Background
