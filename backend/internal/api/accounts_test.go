package api_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"testing"
)

func apiCall(t *testing.T, method, url, token string, payload any) (int, map[string]any) {
	t.Helper()
	var buf bytes.Buffer
	if payload != nil {
		_ = json.NewEncoder(&buf).Encode(payload)
	}
	req, _ := http.NewRequest(method, url, &buf)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("%s %s: %v", method, url, err)
	}
	defer resp.Body.Close()
	out := map[string]any{}
	_ = json.NewDecoder(resp.Body).Decode(&out)
	return resp.StatusCode, out
}

func TestCoursesAndAccounts(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	// Cursos: nombre a partir de año + división, sin duplicados, rango 1..7.
	code, course := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 1, "division": 2})
	if code != http.StatusCreated || course["name"] != "1ro 2da" {
		t.Fatalf("crear curso: %d %v", code, course)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 1, "division": "2"}); code != http.StatusConflict {
		t.Fatalf("curso duplicado debería dar 409, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 8, "division": 1}); code != http.StatusBadRequest {
		t.Fatalf("año 8 debería dar 400, dio %d", code)
	}
	code, c2 := apiCall(t, http.MethodPost, ts.URL+"/api/courses", admin, map[string]any{"year_level": 7, "division": 3})
	if code != http.StatusCreated || c2["name"] != "7mo 3ra" {
		t.Fatalf("crear 7mo 3ra: %d %v", code, c2)
	}

	// Solo dirección gestiona cuentas.
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/accounts", prece, nil); code != http.StatusForbidden {
		t.Fatalf("preceptor no debería listar cuentas, dio %d", code)
	}

	// Crear preceptores y validar datos.
	code, p1 := apiCall(t, http.MethodPost, ts.URL+"/api/accounts", admin, map[string]any{
		"username": "Laura.G", "full_name": "Laura Gómez", "password": "clave-segura", "role": "operator"})
	if code != http.StatusCreated || p1["username"] != "laura.g" {
		t.Fatalf("crear preceptor: %d %v", code, p1)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/accounts", admin, map[string]any{
		"username": "laura.g", "full_name": "Otra", "password": "clave-segura", "role": "operator"}); code != http.StatusConflict {
		t.Fatalf("usuario duplicado debería dar 409, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/accounts", admin, map[string]any{
		"username": "corta", "full_name": "X", "password": "123", "role": "operator"}); code != http.StatusBadRequest {
		t.Fatalf("contraseña corta debería dar 400, dio %d", code)
	}
	_, p2 := apiCall(t, http.MethodPost, ts.URL+"/api/accounts", admin, map[string]any{
		"username": "mario", "full_name": "Mario Ruiz", "password": "clave-segura", "role": "operator"})

	// Asignar cursos; un curso no puede tener dos preceptores.
	p1ID, p2ID := p1["id"].(string), p2["id"].(string)
	code, acc := apiCall(t, http.MethodPut, ts.URL+"/api/accounts/"+p1ID+"/courses", admin,
		map[string]any{"course_ids": []string{course["id"].(string), c2["id"].(string)}})
	if code != http.StatusOK || len(acc["course_ids"].([]any)) != 2 {
		t.Fatalf("asignar cursos: %d %v", code, acc)
	}
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/accounts/"+p2ID+"/courses", admin,
		map[string]any{"course_ids": []string{course["id"].(string)}}); code != http.StatusConflict {
		t.Fatalf("curso ya asignado debería dar 409, dio %d", code)
	}

	// Nueva cuenta puede iniciar sesión; deshabilitada no.
	_ = loginToken(t, ts.URL, "laura.g", "clave-segura")
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/accounts/"+p1ID, admin, map[string]any{
		"username": "laura.g", "full_name": "Laura Gómez", "is_active": false}); code != http.StatusOK {
		t.Fatalf("deshabilitar cuenta: %d", code)
	}
	body, _ := json.Marshal(map[string]string{"email": "laura.g", "password": "clave-segura"})
	resp, _ := http.Post(ts.URL+"/api/auth/login", "application/json", bytes.NewReader(body))
	resp.Body.Close()
	if resp.StatusCode != http.StatusForbidden {
		t.Fatalf("cuenta deshabilitada no debería entrar, dio %d", resp.StatusCode)
	}

	// No se puede eliminar la propia cuenta; sí otra.
	_, list := apiCall(t, http.MethodGet, ts.URL+"/api/auth/me", admin, nil)
	if code, _ := apiCall(t, http.MethodDelete, ts.URL+"/api/accounts/"+list["id"].(string), admin, nil); code != http.StatusConflict {
		t.Fatalf("eliminar la propia cuenta debería dar 409, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodDelete, ts.URL+"/api/accounts/"+p2ID, admin, nil); code != http.StatusNoContent {
		t.Fatalf("eliminar cuenta: %d", code)
	}
}
