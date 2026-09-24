package api_test

import (
	"encoding/base64"
	"encoding/json"
	"net/http"
	"os"
	"testing"
)

func TestImportStudentsFromExampleSheet(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	data, err := os.ReadFile("../importer/testdata/curso_con_alumnos.csv")
	if err != nil {
		t.Fatal(err)
	}
	body := map[string]any{"file_name": "Curso con alumnos - Hoja 1.csv", "file_base64": base64.StdEncoding.EncodeToString(data)}

	// Solo Dirección importa.
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/students/import", prece, body); code != http.StatusForbidden {
		t.Fatalf("preceptor importando debería dar 403, dio %d", code)
	}

	// Vista previa: no guarda nada.
	code, prev := apiCall(t, http.MethodPost, ts.URL+"/api/students/import", admin, body)
	if code != http.StatusOK || prev["course_name"] != "7mo 2da" || prev["course_exists"] != false ||
		prev["to_create"] != float64(3) || prev["applied"] != false {
		t.Fatalf("vista previa: %d %v", code, prev)
	}
	if g := prev["groups_to_create"].([]any); len(g) != 3 {
		t.Fatalf("debería crear los talleres A, B y C: %v", g)
	}

	// Importar.
	body["confirm"] = true
	code, res := apiCall(t, http.MethodPost, ts.URL+"/api/students/import", admin, body)
	if code != http.StatusOK || res["applied"] != true || res["created"] != float64(3) || len(res["apply_failures"].([]any)) != 0 {
		t.Fatalf("importar: %d %v", code, res)
	}

	// Quedan los alumnos en 7mo 2da, cada uno con su taller.
	students := listStudents(t, ts.URL, admin)
	found := 0
	for _, s := range students {
		if s["course_name"] == "7mo 2da" {
			found++
			want := map[string]string{"12345678": "Taller A", "12345679": "Taller B", "12346570": "Taller C"}[s["dni"].(string)]
			if s["workshop_group_name"] != want {
				t.Fatalf("taller de %v: %v, quería %s", s["dni"], s["workshop_group_name"], want)
			}
		}
	}
	if found != 3 {
		t.Fatalf("deberían quedar 3 alumnos en 7mo 2da, hay %d", found)
	}

	// Reimportar la misma planilla: actualiza, no duplica.
	code, again := apiCall(t, http.MethodPost, ts.URL+"/api/students/import", admin, body)
	if code != http.StatusOK || again["updated"] != float64(3) || again["created"] != float64(0) {
		t.Fatalf("reimportar: %d %v", code, again)
	}
	if n := len(listStudents(t, ts.URL, admin)); n != len(students) {
		t.Fatalf("reimportar no debería duplicar alumnos: antes %d, después %d", len(students), n)
	}
}

func listStudents(t *testing.T, base, token string) []map[string]any {
	t.Helper()
	req, _ := http.NewRequest(http.MethodGet, base+"/api/students", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var out []map[string]any
	if err := decodeBody(resp, &out); err != nil {
		t.Fatal(err)
	}
	return out
}

func decodeBody(resp *http.Response, v any) error {
	return json.NewDecoder(resp.Body).Decode(v)
}
