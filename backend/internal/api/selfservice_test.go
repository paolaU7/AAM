package api_test

import (
	"bufio"
	"bytes"
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"
)

func TestSelfServiceProfileAndNotices(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	// Perfil propio: nombre.
	code, p := apiCall(t, http.MethodPut, ts.URL+"/api/me/profile", prece, map[string]any{"full_name": "Ana María Preceptora"})
	if code != http.StatusOK || p["full_name"] != "Ana María Preceptora" || p["role"] != "operator" {
		t.Fatalf("cambiar nombre: %d %v", code, p)
	}
	// Contraseña: exige la actual.
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/me/password", prece,
		map[string]any{"current_password": "mal", "new_password": "nueva-clave-1"}); code != http.StatusBadRequest {
		t.Fatalf("contraseña actual incorrecta debería dar 400, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/me/password", prece,
		map[string]any{"current_password": "12345678", "new_password": "nueva-clave-1"}); code != http.StatusNoContent {
		t.Fatalf("cambiar contraseña: %d", code)
	}
	prece = loginToken(t, ts.URL, "prece", "nueva-clave-1")

	// Foto de perfil.
	png := []byte{0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 9, 9}
	code, p = apiCall(t, http.MethodPut, ts.URL+"/api/me/avatar", prece,
		map[string]any{"content_type": "image/png", "file_base64": base64.StdEncoding.EncodeToString(png)})
	if code != http.StatusOK || p["has_avatar"] != true {
		t.Fatalf("subir foto: %d %v", code, p)
	}
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/me/avatar", prece,
		map[string]any{"content_type": "application/pdf", "file_base64": base64.StdEncoding.EncodeToString(png)}); code != http.StatusBadRequest {
		t.Fatalf("foto en formato inválido debería dar 400, dio %d", code)
	}
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/me/avatar", nil)
	req.Header.Set("Authorization", "Bearer "+prece)
	resp, _ := http.DefaultClient.Do(req)
	got, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK || !bytes.Equal(got, png) {
		t.Fatalf("leer foto: %d", resp.StatusCode)
	}
	// La foto de Dirección es independiente (cada uno solo ve la suya).
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/me/avatar", admin, nil); code != http.StatusNotFound {
		t.Fatalf("dirección no debería tener foto, dio %d", code)
	}

	// Dirección escucha el canal en vivo.
	sseReq, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/events/stream?token="+admin, nil)
	sseResp, err := http.DefaultClient.Do(sseReq)
	if err != nil {
		t.Fatal(err)
	}
	defer sseResp.Body.Close()
	events := make(chan string, 10)
	go func() {
		sc := bufio.NewScanner(sseResp.Body)
		for sc.Scan() {
			events <- sc.Text()
		}
	}()
	time.Sleep(100 * time.Millisecond)

	// Avisos: solo preceptores los envían.
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/notices", admin, map[string]any{"message": "x"}); code != http.StatusForbidden {
		t.Fatalf("dirección enviando aviso debería dar 403, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/notices", prece, map[string]any{"message": "   "}); code != http.StatusBadRequest {
		t.Fatalf("aviso vacío debería dar 400, dio %d", code)
	}
	code, n := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/notices", prece,
		map[string]any{"message": "Mañana falta el preceptor del turno tarde."})
	if code != http.StatusCreated || n["sender_name"] != "Ana María Preceptora" {
		t.Fatalf("enviar aviso: %d %v", code, n)
	}

	// Notificación en vivo para Dirección.
	deadline := time.After(2 * time.Second)
	gotEvent := false
	for !gotEvent {
		select {
		case line := <-events:
			gotEvent = strings.Contains(line, "notice_created")
		case <-deadline:
			t.Fatal("Dirección no recibió la notificación en vivo")
		}
	}

	// Un preceptor no ve la bandeja de Dirección.
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/notices", prece, nil); code != http.StatusForbidden {
		t.Fatalf("preceptor listando avisos de dirección debería dar 403, dio %d", code)
	}

	// Dirección lo ve con el remitente y lo marca leído.
	req, _ = http.NewRequest(http.MethodGet, ts.URL+"/api/notices", nil)
	req.Header.Set("Authorization", "Bearer "+admin)
	resp, _ = http.DefaultClient.Do(req)
	var inbox []map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&inbox)
	resp.Body.Close()
	if len(inbox) != 1 || inbox[0]["sender_name"] != "Ana María Preceptora" || inbox[0]["read_at"] != nil {
		t.Fatalf("bandeja de dirección: %v", inbox)
	}
	if code, r := apiCall(t, http.MethodPut, ts.URL+"/api/notices/"+inbox[0]["id"].(string)+"/read", admin, nil); code != http.StatusOK || r["read_at"] == nil {
		t.Fatalf("marcar leído: %d %v", code, r)
	}

	// El preceptor ve su aviso como leído en su historial.
	req, _ = http.NewRequest(http.MethodGet, ts.URL+"/api/preceptor/notices", nil)
	req.Header.Set("Authorization", "Bearer "+prece)
	resp, _ = http.DefaultClient.Do(req)
	var mine []map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&mine)
	resp.Body.Close()
	if len(mine) != 1 || mine[0]["read_at"] == nil {
		t.Fatalf("historial del preceptor: %v", mine)
	}
}

func TestNoticeStatuses(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	_, n := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/notices", prece, map[string]any{"message": "Falta tiza en 4to 1ra."})
	if n["status"] != "pending" {
		t.Fatalf("un aviso nuevo debería estar pendiente: %v", n)
	}
	id := n["id"].(string)
	setStatus := func(token, status string) (int, map[string]any) {
		return apiCall(t, http.MethodPut, ts.URL+"/api/notices/"+id+"/status", token, map[string]any{"status": status})
	}

	if code, _ := setStatus(prece, "resolved"); code != http.StatusForbidden {
		t.Fatalf("un preceptor no gestiona avisos, dio %d", code)
	}
	if code, _ := setStatus(admin, "archivado"); code != http.StatusBadRequest {
		t.Fatalf("estado inválido debería dar 400, dio %d", code)
	}
	for _, st := range []string{"noted", "resolved", "noted", "ignored", "pending"} {
		code, r := setStatus(admin, st)
		if code != http.StatusOK || r["status"] != st || r["status_by"] != "Dirección AAM" || r["message"] != "Falta tiza en 4to 1ra." {
			t.Fatalf("cambiar a %s: %d %v", st, code, r)
		}
	}

	// Nunca se duplica: sigue habiendo un solo aviso, con su autor y contenido original.
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/notices", nil)
	req.Header.Set("Authorization", "Bearer "+admin)
	resp, _ := http.DefaultClient.Do(req)
	var list []map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&list)
	resp.Body.Close()
	if len(list) != 1 || list[0]["sender_name"] == "" || list[0]["read_at"] == nil {
		t.Fatalf("debería haber un solo aviso, leído: %v", list)
	}
}
