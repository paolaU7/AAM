package api_test

import (
	"net/http"
	"testing"
)

func TestWorkshopGroups(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")

	_, c1 := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 2, "division": 1})
	_, c2 := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 2, "division": 2})
	c1ID, c2ID := c1["id"].(string), c2["id"].(string)

	// Letras consecutivas automáticas.
	var groups []map[string]any
	for _, want := range []string{"Taller A", "Taller B", "Taller C"} {
		code, g := apiCall(t, http.MethodPost, ts.URL+"/api/courses/"+c1ID+"/workshop-groups", admin, nil)
		if code != http.StatusCreated || g["name"] != want {
			t.Fatalf("crear %s: %d %v", want, code, g)
		}
		groups = append(groups, g)
	}
	_, g2A := apiCall(t, http.MethodPost, ts.URL+"/api/courses/"+c2ID+"/workshop-groups", admin, nil)
	if g2A["name"] != "Taller A" {
		t.Fatalf("cada curso empieza en A, dio %v", g2A["name"])
	}

	// Alumno en el curso 1.
	_, st := apiCall(t, http.MethodPost, ts.URL+"/api/students", admin, map[string]any{
		"first_name": "Leo", "last_name": "Sosa", "dni": "45000111", "course_id": c1ID})
	stID := st["id"].(string)
	setGroup := func(groupID any) (int, map[string]any) {
		return apiCall(t, http.MethodPut, ts.URL+"/api/students/"+stID+"/workshop-group", admin, map[string]any{"workshop_group_id": groupID})
	}

	// Asignar, cambiar (nunca queda en dos), grupo de otro curso rechazado, quitar.
	if code, s := setGroup(groups[0]["id"]); code != http.StatusOK || s["workshop_group_name"] != "Taller A" {
		t.Fatalf("asignar Taller A: %d %v", code, s)
	}
	if code, s := setGroup(groups[1]["id"]); code != http.StatusOK || s["workshop_group_name"] != "Taller B" {
		t.Fatalf("cambiar a Taller B: %d %v", code, s)
	}
	if code, _ := setGroup(g2A["id"]); code != http.StatusBadRequest {
		t.Fatalf("grupo de otro curso debería dar 400, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/courses/"+c1ID+"/workshop-groups", admin, nil); code != http.StatusOK {
		t.Fatalf("listar talleres: %d", code)
	}
	if code, s := setGroup(nil); code != http.StatusOK || s["workshop_group_id"] != nil {
		t.Fatalf("quitar taller: %d %v", code, s)
	}

	// Solo se elimina el último grupo; al eliminarlo, sus alumnos quedan sin taller.
	if code, _ := apiCall(t, http.MethodDelete, ts.URL+"/api/workshop-groups/"+groups[0]["id"].(string), admin, nil); code != http.StatusConflict {
		t.Fatalf("eliminar Taller A (no es el último) debería dar 409, dio %d", code)
	}
	setGroup(groups[2]["id"])
	if code, _ := apiCall(t, http.MethodDelete, ts.URL+"/api/workshop-groups/"+groups[2]["id"].(string), admin, nil); code != http.StatusNoContent {
		t.Fatalf("eliminar Taller C: %d", code)
	}
	_, s := apiCall(t, http.MethodPut, ts.URL+"/api/students/"+stID, admin, map[string]any{
		"first_name": "Leo", "last_name": "Sosa", "dni": "45000111", "course_id": c1ID, "is_active": true})
	if s["workshop_group_id"] != nil {
		t.Fatalf("el alumno debería quedar sin taller tras eliminar el grupo: %v", s)
	}
	// El siguiente grupo vuelve a ser C.
	if _, g := apiCall(t, http.MethodPost, ts.URL+"/api/courses/"+c1ID+"/workshop-groups", admin, nil); g["name"] != "Taller C" {
		t.Fatalf("después de borrar C, el siguiente debería ser C, dio %v", g["name"])
	}

	// Cambiar de curso quita el taller.
	setGroup(groups[0]["id"])
	_, s = apiCall(t, http.MethodPut, ts.URL+"/api/students/"+stID, admin, map[string]any{
		"first_name": "Leo", "last_name": "Sosa", "dni": "45000111", "course_id": c2ID, "is_active": true})
	if s["workshop_group_id"] != nil {
		t.Fatalf("al cambiar de curso debería quedar sin taller: %v", s)
	}
}
