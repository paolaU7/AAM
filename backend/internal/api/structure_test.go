package api_test

import (
	"encoding/base64"
	"net/http"
	"testing"

	"github.com/aam/backend/internal/domain"
)

func TestCourseStructureDivisionsPerYear(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	// Por defecto, los 7 años con 3 divisiones.
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/course-structure", nil)
	req.Header.Set("Authorization", "Bearer "+admin)
	resp, _ := http.DefaultClient.Do(req)
	var years []map[string]any
	_ = decodeBody(resp, &years)
	resp.Body.Close()
	if len(years) != 7 || years[0]["divisions"] != float64(3) || years[6]["year"] != float64(7) {
		t.Fatalf("estructura por defecto: %v", years)
	}

	put := func(token string, year string, n int) int {
		code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/course-structure/"+year, token, map[string]any{"divisions": n})
		return code
	}
	if code := put(prece, "1", 5); code != http.StatusForbidden {
		t.Fatalf("preceptor no configura divisiones, dio %d", code)
	}
	if code := put(admin, "1", 2); code != http.StatusBadRequest {
		t.Fatalf("menos de 3 divisiones debería dar 400, dio %d", code)
	}
	if code := put(admin, "8", 3); code != http.StatusBadRequest {
		t.Fatalf("no existe 8.º año, dio %d", code)
	}
	if code := put(admin, "1", 5); code != http.StatusOK {
		t.Fatalf("configurar 5 divisiones: %d", code)
	}

	// Cursos dentro y fuera del límite configurado.
	code, c5 := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 1, "division": 5})
	if code != http.StatusCreated || c5["name"] != "1ro 5ta" {
		t.Fatalf("crear 1ro 5ta: %d %v", code, c5)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 1, "division": 6}); code != http.StatusBadRequest {
		t.Fatalf("1ro 6ta supera lo configurado, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 2, "division": 4}); code != http.StatusBadRequest {
		t.Fatalf("2.º año tiene 3 divisiones, 2do 4ta debería dar 400, dio %d", code)
	}

	// Reducir con un curso existente en las divisiones que se quitan: bloqueado.
	code, body := apiCall(t, http.MethodPut, ts.URL+"/api/course-structure/1", admin, map[string]any{"divisions": 4})
	if code != http.StatusConflict {
		t.Fatalf("reducir con 1ro 5ta existente debería dar 409, dio %d %v", code, body)
	}
	// Eliminado el curso, sí se puede reducir.
	if code, _ := apiCall(t, http.MethodDelete, ts.URL+"/api/courses/"+c5["id"].(string), admin, nil); code != http.StatusNoContent {
		t.Fatalf("eliminar curso: %d", code)
	}
	if code := put(admin, "1", 4); code != http.StatusOK {
		t.Fatalf("reducir sin cursos afectados: %d", code)
	}

	// La importación respeta las divisiones configuradas.
	csv := "Año:,2\nDivision:,5\n#,Dni,Nombre/s,Apellido/s,Grupo de taller\n#1,30111222,Ana,Paz,\n"
	code, _ = apiCall(t, http.MethodPost, ts.URL+"/api/students/import", admin, map[string]any{
		"file_name": "x.csv", "file_base64": base64.StdEncoding.EncodeToString([]byte(csv))})
	if code != http.StatusBadRequest {
		t.Fatalf("importar 2do 5ta (2.º año tiene 3 divisiones) debería dar 400, dio %d", code)
	}
}

func TestCourseNamesForHighDivisions(t *testing.T) {
	want := map[int]string{1: "1ra", 2: "2da", 3: "3ra", 4: "4ta", 7: "7ma", 8: "8va", 9: "9na", 10: "10ma", 11: "11va"}
	for d, w := range want {
		if got := domain.CourseName(1, d); got != "1ro "+w {
			t.Fatalf("división %d: %q, quería %q", d, got, "1ro "+w)
		}
	}
}
