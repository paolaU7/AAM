package api

import (
	"encoding/base64"
	"net/http"
	"strconv"
	"strings"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/importer"
	"github.com/aam/backend/internal/store"
	"github.com/aam/backend/internal/xlsx"
)

// Importación de alumnos por curso desde la planilla (Excel .xlsx o CSV).
//   - confirm=false: solo analiza y devuelve la vista previa (no guarda nada).
//   - confirm=true: crea el curso si no existe, los talleres que falten y los alumnos.
// Un DNI que ya está en el mismo curso se actualiza (nombre y taller); si está en otro
// curso, esa fila no se importa.

type importRowResult struct {
	importer.Row
	Action string `json:"action"` // create | update | error
}

type importResult struct {
	Year          int               `json:"year"`
	Division      int               `json:"division"`
	CourseName    string            `json:"course_name"`
	CourseExists  bool              `json:"course_exists"`
	GroupsToAdd   []string          `json:"groups_to_create"`
	Rows          []importRowResult `json:"rows"`
	ToCreate      int               `json:"to_create"`
	ToUpdate      int               `json:"to_update"`
	WithErrors    int               `json:"with_errors"`
	Applied       bool              `json:"applied"`
	Created       int               `json:"created"`
	Updated       int               `json:"updated"`
	ApplyFailures []importRowResult `json:"apply_failures"`
}

// POST /api/students/import {"file_name": "...", "file_base64": "...", "confirm": false}
func (s *Server) handleImportStudents(w http.ResponseWriter, r *http.Request) {
	var body struct {
		FileName   string `json:"file_name"`
		FileBase64 string `json:"file_base64"`
		Confirm    bool   `json:"confirm"`
	}
	if err := decodeJSON(r, &body); err != nil {
		writeErr(w, err)
		return
	}
	data, err := base64.StdEncoding.DecodeString(body.FileBase64)
	if err != nil || len(data) == 0 {
		writeErr(w, domain.NewError(400, "El archivo está vacío o dañado."))
		return
	}
	sheet, err := importer.Parse(body.FileName, data)
	if err != nil {
		writeErr(w, err)
		return
	}
	ctx := r.Context()
	if maxDiv, err := s.divisionCount(ctx, sheet.Year); err != nil {
		writeErr(w, err)
		return
	} else if sheet.Division > maxDiv {
		writeErr(w, domain.Errorf(400, "%d.º año tiene %d divisiones configuradas y la planilla es de la división %d. Aumentá las divisiones de ese año en Cursos y volvé a importar.",
			sheet.Year, maxDiv, sheet.Division))
		return
	}

	res := importResult{Year: sheet.Year, Division: sheet.Division, CourseName: domain.CourseName(sheet.Year, sheet.Division),
		GroupsToAdd: []string{}, ApplyFailures: []importRowResult{}}

	// Curso de la planilla.
	courses, err := s.Store.ListCourses(ctx)
	if err != nil {
		writeErr(w, err)
		return
	}
	var course *domain.Course
	for i := range courses {
		if courses[i].YearLevel == sheet.Year && courses[i].Division == strconv.Itoa(sheet.Division) {
			course = &courses[i]
			break
		}
	}
	res.CourseExists = course != nil

	// Talleres existentes y los que hay que crear (las letras deben ser consecutivas).
	existingGroups := map[string]string{} // letra -> id
	if course != nil {
		groups, err := s.Store.ListWorkshopGroups(ctx, course.ID)
		if err != nil {
			writeErr(w, err)
			return
		}
		for _, g := range groups {
			existingGroups[g.Label] = g.ID
		}
	}
	maxGroup := byte(0)
	for _, row := range sheet.Rows {
		if row.Error == "" && row.Group != "" && row.Group[0] > maxGroup {
			maxGroup = row.Group[0]
		}
	}
	for l := byte('A'); maxGroup != 0 && l <= maxGroup; l++ {
		if _, ok := existingGroups[string(l)]; !ok {
			res.GroupsToAdd = append(res.GroupsToAdd, string(l))
		}
	}

	// Alumnos ya cargados, por DNI.
	all, err := s.Store.ListStudents(ctx, "", "", false)
	if err != nil {
		writeErr(w, err)
		return
	}
	byDNI := map[string]domain.Student{}
	for _, st := range all {
		byDNI[st.DNI] = st
	}

	for _, row := range sheet.Rows {
		rr := importRowResult{Row: row}
		switch existing, found := byDNI[row.DNI]; {
		case row.Error != "":
			rr.Action = "error"
		case found && (course == nil || existing.CourseID != course.ID):
			rr.Action = "error"
			rr.Error = "Ese DNI ya está cargado en otro curso (" + existing.CourseName + "). Cambialo de curso desde el padrón."
		case found:
			rr.Action = "update"
		default:
			rr.Action = "create"
		}
		switch rr.Action {
		case "create":
			res.ToCreate++
		case "update":
			res.ToUpdate++
		default:
			res.WithErrors++
		}
		res.Rows = append(res.Rows, rr)
	}

	if !body.Confirm {
		writeJSON(w, http.StatusOK, res)
		return
	}
	if res.ToCreate+res.ToUpdate == 0 {
		writeErr(w, domain.NewError(400, "No hay alumnos válidos para importar. Corregí los errores de la planilla."))
		return
	}

	// --- Aplicar ---
	if course == nil {
		cfg, err := s.Store.GetSchoolConfig(ctx)
		if err != nil {
			writeErr(w, err)
			return
		}
		c, err := s.Store.CreateCourse(ctx, store.CreateCourseInput{
			Name: res.CourseName, Shift: "morning", YearLevel: sheet.Year, Division: strconv.Itoa(sheet.Division),
			StartTime: cfg.DefaultStartTime, LateToleranceMinutes: cfg.LateToleranceMinutes,
		})
		if err != nil {
			writeErr(w, err)
			return
		}
		course = &c
	}
	for range res.GroupsToAdd {
		g, err := s.Store.CreateWorkshopGroup(ctx, course.ID)
		if err != nil {
			writeErr(w, err)
			return
		}
		existingGroups[g.Label] = g.ID
	}

	for _, rr := range res.Rows {
		if rr.Action == "error" {
			continue
		}
		var st domain.Student
		var err error
		if rr.Action == "create" {
			st, err = s.Store.CreateStudent(ctx, store.CreateStudentInput{
				FirstName: rr.FirstName, LastName: rr.LastName, DNI: rr.DNI, CourseID: course.ID,
			})
		} else {
			prev := byDNI[rr.DNI]
			st, err = s.Store.UpdateStudent(ctx, prev.ID, store.UpdateStudentInput{
				FirstName: rr.FirstName, LastName: rr.LastName, DNI: rr.DNI, CourseID: course.ID, IsActive: true,
			})
		}
		if err == nil {
			groupID := ""
			if rr.Group != "" {
				groupID = existingGroups[rr.Group]
			}
			if groupID != "" || (st.WorkshopGroupID != nil && rr.Group == "") {
				_, err = s.Store.SetStudentWorkshopGroup(ctx, st.ID, groupID)
			}
		}
		if err != nil {
			fail := rr
			fail.Action = "error"
			fail.Error = strings.TrimSpace(err.Error())
			res.ApplyFailures = append(res.ApplyFailures, fail)
			continue
		}
		if rr.Action == "create" {
			res.Created++
		} else {
			res.Updated++
		}
	}
	res.Applied = true
	res.CourseExists = true
	writeJSON(w, http.StatusOK, res)
}

// handleImportTemplate descarga la plantilla "Curso con alumnos" en Excel (.xlsx),
// con la misma estructura que entiende el importador.
func (s *Server) handleImportTemplate(w http.ResponseWriter, _ *http.Request) {
	rows := [][]xlsx.Cell{
		{xlsx.B("Año:"), xlsx.N(1), xlsx.S("(Solo el número, del 1 al 7)")},
		{xlsx.B("Division:"), xlsx.N(1), xlsx.S("(Solo el número)")},
		{},
		{xlsx.S(""), xlsx.S("Sin puntos ni espacios"), xlsx.S(""), xlsx.S(""), xlsx.S("A, B, C, etc. (opcional)")},
		{xlsx.B("#"), xlsx.B("Dni"), xlsx.B("Nombre/s"), xlsx.B("Apellido/s"), xlsx.B("Grupo de taller")},
	}
	for i := 1; i <= 30; i++ {
		row := []xlsx.Cell{xlsx.S("#" + strconv.Itoa(i))}
		if i == 30 {
			row = append(row, xlsx.S(""), xlsx.S(""), xlsx.S(""), xlsx.S(""), xlsx.S("Agregar más filas de ser necesario"))
		}
		rows = append(rows, row)
	}
	data, err := xlsx.Build(xlsx.Sheet{Name: "Curso con alumnos", Rows: rows, Widths: []float64{10, 22, 24, 24, 26, 34}})
	if err != nil {
		writeErr(w, err)
		return
	}
	writeXLSX(w, "AAM - Plantilla curso con alumnos.xlsx", data)
}
