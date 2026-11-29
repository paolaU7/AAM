package importer

import (
	"archive/zip"
	"bytes"
	"fmt"
	"os"
	"strings"
	"testing"
)

func checkExample(t *testing.T, sh Sheet) {
	t.Helper()
	if sh.Year != 7 || sh.Division != 2 {
		t.Fatalf("curso: año %d división %d", sh.Year, sh.Division)
	}
	if len(sh.Rows) != 3 {
		t.Fatalf("debería leer 3 alumnos (las filas vacías se ignoran), leyó %d: %+v", len(sh.Rows), sh.Rows)
	}
	want := []Row{
		{DNI: "12345678", FirstName: "a", LastName: "aa", Group: "A"},
		{DNI: "12345679", FirstName: "b", LastName: "bb", Group: "B"},
		{DNI: "12346570", FirstName: "c", LastName: "cc", Group: "C"},
	}
	for i, w := range want {
		g := sh.Rows[i]
		if g.DNI != w.DNI || g.FirstName != w.FirstName || g.LastName != w.LastName || g.Group != w.Group || g.Error != "" {
			t.Fatalf("fila %d: %+v, quería %+v", i, g, w)
		}
	}
}

// El CSV exactamente como lo exporta la planilla de ejemplo.
func TestParseExampleCSV(t *testing.T) {
	data, err := os.ReadFile("testdata/curso_con_alumnos.csv")
	if err != nil {
		t.Fatal(err)
	}
	sh, err := Parse("Curso con alumnos - Hoja 1.csv", data)
	if err != nil {
		t.Fatal(err)
	}
	checkExample(t, sh)
}

// CSV con punto y coma (Excel en español).
func TestParseSemicolonCSV(t *testing.T) {
	data, _ := os.ReadFile("testdata/curso_con_alumnos.csv")
	semi := strings.ReplaceAll(string(data), ",", ";")
	semi = strings.ReplaceAll(semi, `"A; B; C; etc"`, "A B C")
	sh, err := Parse("curso.csv", []byte(semi))
	if err != nil {
		t.Fatal(err)
	}
	checkExample(t, sh)
}

// buildXLSX arma un .xlsx mínimo (como el que genera Excel o Google Sheets) con la grilla.
func buildXLSX(t *testing.T, grid [][]string, numericCols map[int]bool) []byte {
	t.Helper()
	var shared []string
	idx := map[string]int{}
	var rows strings.Builder
	for r, row := range grid {
		fmt.Fprintf(&rows, `<row r="%d">`, r+1)
		for c, v := range row {
			if v == "" {
				continue
			}
			ref := fmt.Sprintf("%c%d", 'A'+c, r+1)
			if numericCols[c] && r > 4 {
				fmt.Fprintf(&rows, `<c r="%s"><v>%s</v></c>`, ref, v) // número
				continue
			}
			i, ok := idx[v]
			if !ok {
				i = len(shared)
				idx[v] = i
				shared = append(shared, v)
			}
			fmt.Fprintf(&rows, `<c r="%s" t="s"><v>%d</v></c>`, ref, i)
		}
		rows.WriteString(`</row>`)
	}
	var sst strings.Builder
	sst.WriteString(`<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">`)
	for _, s := range shared {
		fmt.Fprintf(&sst, `<si><t>%s</t></si>`, s)
	}
	sst.WriteString(`</sst>`)

	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	add := func(name, content string) {
		f, _ := zw.Create(name)
		_, _ = f.Write([]byte(content))
	}
	add("xl/workbook.xml", `<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Hoja 1" sheetId="1" r:id="rId1"/></sheets></workbook>`)
	add("xl/_rels/workbook.xml.rels", `<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="worksheet" Target="worksheets/sheet1.xml"/></Relationships>`)
	add("xl/sharedStrings.xml", sst.String())
	add("xl/worksheets/sheet1.xml", `<?xml version="1.0"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>`+rows.String()+`</sheetData></worksheet>`)
	_ = zw.Close()
	return buf.Bytes()
}

// La misma planilla en .xlsx, con el año, la división y los DNI guardados como números.
func TestParseExampleXLSX(t *testing.T) {
	grid := [][]string{
		{"Año:", "7", "(Solo el numero)"},
		{"Division:", "2", "(Solo el numero)"},
		{},
		{"", "Sin puntos ni espacios", "", "", "A, B, C, etc"},
		{"# ", "Dni", "Nombre/s", "Apellido/s", "Grupo de taller"},
		{"#1", "12345678", "a", "aa", "a "},
		{"#2", "1.2345679E7", "b", "bb", "b"},
		{"#3", "12346570", "c", "cc", "c"},
		{"#4"},
		{"#26", "", "", "", "", "", "Agregar mas filas de ser necesario"},
	}
	sh, err := Parse("Curso con alumnos.xlsx", buildXLSX(t, grid, map[int]bool{1: true}))
	if err != nil {
		t.Fatal(err)
	}
	checkExample(t, sh)
}

func TestParseRowErrors(t *testing.T) {
	csv := "Año:,4\nDivision:,1\n#,Dni,Nombre/s,Apellido/s,Grupo de taller\n" +
		"#1,12.345.678,Ana,Paz,A\n" + // puntos: se limpian
		"#2,123,Beto,Ruiz,\n" + // DNI corto
		"#3,23456789,,Gil,B\n" + // sin nombre
		"#4,34567890,Caro,Sosa,AB\n" + // grupo inválido
		"#5,12345678,Dani,Paz,\n" // DNI repetido
	sh, err := Parse("x.csv", []byte(csv))
	if err != nil {
		t.Fatal(err)
	}
	if sh.Rows[0].Error != "" || sh.Rows[0].DNI != "12345678" {
		t.Fatalf("fila 1 debería ser válida: %+v", sh.Rows[0])
	}
	for i := 1; i < 5; i++ {
		if sh.Rows[i].Error == "" {
			t.Fatalf("fila %d debería tener error: %+v", i+1, sh.Rows[i])
		}
	}
}

func TestParseMissingCourse(t *testing.T) {
	if _, err := Parse("x.csv", []byte("#,Dni,Nombre/s,Apellido/s\n#1,12345678,a,b\n")); err == nil {
		t.Fatal("sin año/división debería dar error")
	}
	if _, err := Parse("x.csv", []byte("Año:,9\nDivision:,1\n#,Dni,Nombre/s,Apellido/s\n#1,12345678,a,b\n")); err == nil {
		t.Fatal("año fuera de rango debería dar error")
	}
}
