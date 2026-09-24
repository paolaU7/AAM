package api_test

import (
	"bytes"
	"io"
	"net/http"
	"strings"
	"testing"

	"github.com/aam/backend/internal/importer"
)

// La plantilla se descarga en .xlsx y, completada, la entiende el importador.
func TestImportTemplateXLSX(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	get := func(token string) *http.Response {
		req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/students/import/template.xlsx", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		return resp
	}
	if r := get(prece); r.StatusCode != http.StatusForbidden {
		t.Fatalf("un preceptor no descarga la plantilla, dio %d", r.StatusCode)
	}
	resp := get(admin)
	data, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK || !bytes.HasPrefix(data, []byte("PK")) {
		t.Fatalf("plantilla: %d", resp.StatusCode)
	}
	if cd := resp.Header.Get("Content-Disposition"); !strings.Contains(cd, "Plantilla curso con alumnos.xlsx") {
		t.Fatalf("nombre: %s", cd)
	}
	// Vacía: el importador la lee (año/división) pero avisa que no hay alumnos.
	if _, err := importer.Parse("plantilla.xlsx", data); err == nil {
		t.Fatal("una plantilla sin alumnos debería dar error de 'sin alumnos'")
	} else if strings.Contains(err.Error(), "No se pudo leer el archivo Excel") {
		t.Fatalf("el importador no pudo leer la plantilla: %v", err)
	}
}
