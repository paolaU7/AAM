package xlsx

import (
	"archive/zip"
	"bytes"
	"encoding/xml"
	"io"
	"strings"
	"testing"
)

func TestBuildIsValidOpenXML(t *testing.T) {
	data, err := Build(Sheet{Name: "Asistencia: hoy/ayer", FreezeHeader: true, Widths: []float64{10, 20},
		Rows: [][]Cell{{B("Alumno"), B("DNI")}, {S("Peña & <Ñandú>"), N(12345678)}}})
	if err != nil {
		t.Fatal(err)
	}
	zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		t.Fatalf("no es un zip: %v", err)
	}
	need := map[string]bool{"[Content_Types].xml": false, "_rels/.rels": false, "xl/workbook.xml": false,
		"xl/_rels/workbook.xml.rels": false, "xl/styles.xml": false, "xl/worksheets/sheet1.xml": false}
	for _, f := range zr.File {
		rc, _ := f.Open()
		b, _ := io.ReadAll(rc)
		rc.Close()
		// Cada parte tiene que ser XML bien formado.
		dec := xml.NewDecoder(bytes.NewReader(b))
		for {
			if _, err := dec.Token(); err == io.EOF {
				break
			} else if err != nil {
				t.Fatalf("%s: XML inválido: %v", f.Name, err)
			}
		}
		if _, ok := need[f.Name]; ok {
			need[f.Name] = true
		}
		if f.Name == "xl/worksheets/sheet1.xml" && !strings.Contains(string(b), "Peña &amp; &lt;Ñandú&gt;") {
			t.Fatalf("texto mal escapado: %s", b)
		}
		if f.Name == "xl/workbook.xml" && !strings.Contains(string(b), `name="Asistencia- hoy-ayer"`) {
			t.Fatalf("nombre de hoja inválido: %s", b)
		}
	}
	for n, ok := range need {
		if !ok {
			t.Fatalf("falta %s", n)
		}
	}
}

func TestColName(t *testing.T) {
	for i, want := range map[int]string{0: "A", 25: "Z", 26: "AA", 51: "AZ", 52: "BA", 701: "ZZ", 702: "AAA"} {
		if got := ColName(i); got != want {
			t.Fatalf("ColName(%d) = %s, want %s", i, got, want)
		}
	}
}
