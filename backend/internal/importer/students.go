// Package importer lee la planilla de alumnos por curso (Excel .xlsx o CSV).
//
// Formato esperado (plantilla "Curso con alumnos"):
//
//	Año:      | 7 | (Solo el numero)
//	Division: | 2 | (Solo el numero)
//	(filas libres / aclaraciones)
//	#   | Dni      | Nombre/s | Apellido/s | Grupo de taller
//	#1  | 12345678 | Ana      | Paz        | A
//	#2  | ...
//
// Las columnas se ubican por el texto del encabezado (no por posición) y las filas
// totalmente vacías se ignoran.
package importer

import (
	"archive/zip"
	"bytes"
	"encoding/csv"
	"encoding/xml"
	"fmt"
	"io"
	"path"
	"strconv"
	"strings"
	"unicode"

	"github.com/aam/backend/internal/domain"
)

// Row es un alumno leído de la planilla (con su número de fila para los errores).
type Row struct {
	Line      int    `json:"row"`
	DNI       string `json:"dni"`
	FirstName string `json:"first_name"`
	LastName  string `json:"last_name"`
	Group     string `json:"group"` // letra del taller ("A", "B"...) o vacío
	Error     string `json:"error,omitempty"`
}

// Sheet es la planilla interpretada.
type Sheet struct {
	Year     int   `json:"year"`
	Division int   `json:"division"`
	Rows     []Row `json:"rows"`
}

// Parse interpreta un archivo .xlsx o .csv según su nombre/contenido.
func Parse(fileName string, data []byte) (Sheet, error) {
	var grid [][]string
	var err error
	if bytes.HasPrefix(data, []byte("PK")) { // .xlsx es un zip
		grid, err = readXLSX(data)
	} else if strings.HasSuffix(strings.ToLower(fileName), ".xls") {
		return Sheet{}, domain.NewError(400, "El formato .xls (Excel 97) no es compatible. Guardá la planilla como .xlsx o .csv.")
	} else {
		grid, err = readCSV(data)
	}
	if err != nil {
		return Sheet{}, err
	}
	return parseGrid(grid)
}

// norm pasa a minúsculas, saca tildes, espacios y signos para comparar encabezados.
func norm(s string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(strings.TrimSpace(s)) {
		switch r {
		case 'á':
			r = 'a'
		case 'é':
			r = 'e'
		case 'í':
			r = 'i'
		case 'ó':
			r = 'o'
		case 'ú', 'ü':
			r = 'u'
		case 'ñ':
			r = 'n'
		}
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func cell(row []string, i int) string {
	if i < 0 || i >= len(row) {
		return ""
	}
	return strings.TrimSpace(row[i])
}

// cleanNumber convierte "12345678.0" / "1.2345678E7" (como guarda Excel los números) en "12345678".
func cleanNumber(s string) string {
	s = strings.TrimSpace(s)
	if f, err := strconv.ParseFloat(s, 64); err == nil && f == float64(int64(f)) && strings.ContainsAny(s, ".eE") {
		return strconv.FormatInt(int64(f), 10)
	}
	return s
}

// firstNumber busca el primer valor numérico de la fila a partir de la columna from.
func firstNumber(row []string, from int) (int, bool) {
	for i := from; i < len(row); i++ {
		if n, err := strconv.Atoi(cleanNumber(row[i])); err == nil {
			return n, true
		}
	}
	return 0, false
}

func parseGrid(grid [][]string) (Sheet, error) {
	sh := Sheet{}
	header := -1
	cDNI, cFirst, cLast, cGroup := -1, -1, -1, -1

	for i, row := range grid {
		if header >= 0 {
			break
		}
		for j, v := range row {
			n := norm(v)
			switch {
			case strings.HasPrefix(n, "ano") && len(n) <= 4 && sh.Year == 0:
				if y, ok := firstNumber(row, j+1); ok {
					sh.Year = y
				}
			case strings.HasPrefix(n, "division") && sh.Division == 0:
				if d, ok := firstNumber(row, j+1); ok {
					sh.Division = d
				}
			case n == "dni" || n == "documento":
				header = i
			}
		}
		if header == i {
			for j, v := range row {
				n := norm(v)
				switch {
				case n == "dni" || n == "documento":
					cDNI = j
				case strings.HasPrefix(n, "nombre"):
					cFirst = j
				case strings.HasPrefix(n, "apellido"):
					cLast = j
				case strings.Contains(n, "taller") || strings.HasPrefix(n, "grupo"):
					cGroup = j
				}
			}
		}
	}

	if sh.Year < 1 || sh.Year > 7 {
		return sh, domain.NewError(400, `No se encontró el año del curso (1 a 7). Completá la celda al lado de "Año:".`)
	}
	if sh.Division < 1 || sh.Division > domain.MaxDivisions {
		return sh, domain.NewError(400, `No se encontró la división del curso. Completá la celda al lado de "Division:" (solo el número).`)
	}
	if header < 0 || cDNI < 0 || cFirst < 0 || cLast < 0 {
		return sh, domain.NewError(400, "No se encontró el encabezado de alumnos (columnas Dni, Nombre/s y Apellido/s).")
	}

	seen := map[string]int{}
	for i := header + 1; i < len(grid); i++ {
		row := grid[i]
		rawDNI := cleanNumber(cell(row, cDNI))
		first, last := cell(row, cFirst), cell(row, cLast)
		group := strings.ToUpper(strings.TrimSpace(cell(row, cGroup)))
		if rawDNI == "" && first == "" && last == "" && group == "" {
			continue // fila vacía de la plantilla
		}
		r := Row{Line: i + 1, DNI: rawDNI, FirstName: first, LastName: last, Group: group}
		switch dni, err := domain.NormalizeDNI(rawDNI); {
		case rawDNI == "":
			r.Error = "Falta el DNI."
		case err != nil:
			r.Error = "DNI inválido: tiene que tener entre 6 y 10 números, sin puntos ni espacios."
		case first == "" || last == "":
			r.Error = "Falta el nombre o el apellido."
		case group != "" && (len(group) != 1 || group[0] < 'A' || group[0] > 'Z'):
			r.Error = `Grupo de taller inválido: usá una sola letra (A, B, C...) o dejalo vacío.`
		default:
			r.DNI = dni
			if prev, dup := seen[dni]; dup {
				r.Error = fmt.Sprintf("DNI repetido en la planilla (ya está en la fila %d).", prev)
			} else {
				seen[dni] = r.Line
			}
		}
		sh.Rows = append(sh.Rows, r)
	}
	if len(sh.Rows) == 0 {
		return sh, domain.NewError(400, "La planilla no tiene alumnos cargados.")
	}
	return sh, nil
}

// ---------- CSV ----------

func readCSV(data []byte) ([][]string, error) {
	data = bytes.TrimPrefix(data, []byte{0xEF, 0xBB, 0xBF}) // BOM de Excel
	sep := ','
	if first, _, _ := bytes.Cut(data, []byte("\n")); bytes.Count(first, []byte(";")) > bytes.Count(first, []byte(",")) {
		sep = ';' // Excel en español guarda CSV con punto y coma
	}
	r := csv.NewReader(bytes.NewReader(data))
	r.Comma = sep
	r.FieldsPerRecord = -1
	r.LazyQuotes = true
	grid, err := r.ReadAll()
	if err != nil {
		return nil, domain.NewError(400, "No se pudo leer el archivo CSV.")
	}
	return grid, nil
}

// ---------- XLSX (zip + XML, sin dependencias) ----------

type xlsxSST struct {
	Items []struct {
		T    string `xml:"t"`
		Runs []struct {
			T string `xml:"t"`
		} `xml:"r"`
	} `xml:"si"`
}

type xlsxSheet struct {
	Rows []struct {
		R     int `xml:"r,attr"`
		Cells []struct {
			Ref    string `xml:"r,attr"`
			Type   string `xml:"t,attr"`
			Value  string `xml:"v"`
			Inline struct {
				T string `xml:"t"`
			} `xml:"is"`
		} `xml:"c"`
	} `xml:"sheetData>row"`
}

type xlsxWorkbook struct {
	Sheets []struct {
		RID string `xml:"http://schemas.openxmlformats.org/officeDocument/2006/relationships id,attr"`
	} `xml:"sheets>sheet"`
}

type xlsxRels struct {
	Rels []struct {
		ID     string `xml:"Id,attr"`
		Target string `xml:"Target,attr"`
	} `xml:"Relationship"`
}

func readXLSX(data []byte) ([][]string, error) {
	bad := domain.NewError(400, "No se pudo leer el archivo Excel. Guardalo como .xlsx o .csv y probá de nuevo.")
	zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return nil, bad
	}
	files := map[string]*zip.File{}
	for _, f := range zr.File {
		files[f.Name] = f
	}
	read := func(name string) ([]byte, bool) {
		f, ok := files[name]
		if !ok {
			return nil, false
		}
		rc, err := f.Open()
		if err != nil {
			return nil, false
		}
		defer rc.Close()
		b, err := io.ReadAll(io.LimitReader(rc, 20<<20))
		return b, err == nil
	}

	// Primera hoja del libro (con fallback a sheet1.xml).
	sheetPath := "xl/worksheets/sheet1.xml"
	if wbRaw, ok := read("xl/workbook.xml"); ok {
		var wb xlsxWorkbook
		if xml.Unmarshal(wbRaw, &wb) == nil && len(wb.Sheets) > 0 {
			if relRaw, ok := read("xl/_rels/workbook.xml.rels"); ok {
				var rels xlsxRels
				if xml.Unmarshal(relRaw, &rels) == nil {
					for _, rel := range rels.Rels {
						if rel.ID == wb.Sheets[0].RID {
							t := strings.TrimPrefix(rel.Target, "/")
							if !strings.HasPrefix(t, "xl/") {
								t = path.Join("xl", t)
							}
							sheetPath = t
						}
					}
				}
			}
		}
	}

	var strs []string
	if raw, ok := read("xl/sharedStrings.xml"); ok {
		var sst xlsxSST
		if err := xml.Unmarshal(raw, &sst); err != nil {
			return nil, bad
		}
		for _, it := range sst.Items {
			if len(it.Runs) > 0 {
				var b strings.Builder
				for _, r := range it.Runs {
					b.WriteString(r.T)
				}
				strs = append(strs, b.String())
			} else {
				strs = append(strs, it.T)
			}
		}
	}

	raw, ok := read(sheetPath)
	if !ok {
		return nil, bad
	}
	var sh xlsxSheet
	if err := xml.Unmarshal(raw, &sh); err != nil {
		return nil, bad
	}
	var grid [][]string
	for ri, row := range sh.Rows {
		idx := row.R - 1
		if idx < 0 {
			idx = ri
		}
		for len(grid) <= idx {
			grid = append(grid, nil)
		}
		for ci, c := range row.Cells {
			col := colIndex(c.Ref)
			if col < 0 {
				col = ci
			}
			v := c.Value
			switch c.Type {
			case "s":
				if n, err := strconv.Atoi(v); err == nil && n >= 0 && n < len(strs) {
					v = strs[n]
				}
			case "inlineStr":
				v = c.Inline.T
			}
			for len(grid[idx]) <= col {
				grid[idx] = append(grid[idx], "")
			}
			grid[idx][col] = v
		}
	}
	return grid, nil
}

// colIndex convierte la referencia de celda ("C7") en índice de columna (2).
func colIndex(ref string) int {
	n := 0
	found := false
	for _, r := range ref {
		if r >= 'A' && r <= 'Z' {
			n = n*26 + int(r-'A'+1)
			found = true
		} else {
			break
		}
	}
	if !found {
		return -1
	}
	return n - 1
}
