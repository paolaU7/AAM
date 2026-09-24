package api_test

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/aam/backend/internal/api"
	"github.com/aam/backend/internal/auth"
	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/realtime"
	"github.com/aam/backend/internal/store"
)

func setupTestServer(t *testing.T) (*httptest.Server, *store.MemoryStore, *realtime.Hub) {
	t.Helper()
	repo := store.NewMemoryStore()
	if err := repo.SeedDemo(context.Background()); err != nil {
		t.Fatalf("seed failed: %v", err)
	}
	hub := realtime.NewHub(5 * time.Minute)
	jwtMgr := auth.NewManager("test-secret-32-bytes-minimum-key", time.Hour)
	srv := api.NewServer(repo, hub, jwtMgr, 3, []string{"*"})
	ts := httptest.NewServer(srv.Router())
	t.Cleanup(ts.Close)
	return ts, repo, hub
}

func loginToken(t *testing.T, baseURL, email, password string) string {
	t.Helper()
	body, _ := json.Marshal(map[string]string{"email": email, "password": password})
	resp, err := http.Post(baseURL+"/api/auth/login", "application/json", bytes.NewReader(body))
	if err != nil {
		t.Fatalf("login err: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("login status = %d", resp.StatusCode)
	}
	var res struct {
		AccessToken string `json:"access_token"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&res)
	return res.AccessToken
}

func doDeviceReq(t *testing.T, method, url, apiKey string, payload any) *http.Response {
	t.Helper()
	var buf bytes.Buffer
	if payload != nil {
		_ = json.NewEncoder(&buf).Encode(payload)
	}
	req, _ := http.NewRequest(method, url, &buf)
	req.Header.Set("Content-Type", "application/json")
	if apiKey != "" {
		req.Header.Set("X-API-Key", apiKey)
		req.Header.Set("Authorization", "Bearer "+apiKey)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("http %s %s failed: %v", method, url, err)
	}
	return resp
}

func TestReaderOldContractAndIdempotency(t *testing.T) {
	ts, _, _ := setupTestServer(t)

	// 1. Unauthorized without API key
	resp := doDeviceReq(t, http.MethodGet, ts.URL+"/device/health", "", nil)
	resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 without api key, got %d", resp.StatusCode)
	}

	// 2. Valid health and status check (reader f3ba715 uses /device/health and /device/status)
	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/health", store.DemoTotemHallKey, nil)
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on health, got %d", resp.StatusCode)
	}
	resp.Body.Close()

	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/status", store.DemoTotemHallKey, nil)
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on status, got %d", resp.StatusCode)
	}
	var statusBody map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&statusBody)
	resp.Body.Close()
	if statusBody["mode"] != "attendance" {
		t.Fatalf("expected attendance mode, got %v", statusBody["mode"])
	}

	// 3. Student 3 (Lucas Peralta, 7-byte UID 04112233445566) has no seed attendance today -> 201 Created
	ulid1 := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":              ulid1,
		"record_id":       ulid1,
		"tag_uid":         "04:11:22:33:44:55:66",
		"device_id":       "ESP32-FAKE",
		"recorded_at":     time.Now().UTC().Format(time.RFC3339),
		"entry_timestamp": time.Now().UTC().Format(time.RFC3339),
	})
	if resp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 created, got %d", resp.StatusCode)
	}
	var attRes map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&attRes)
	resp.Body.Close()
	if attRes["stored"] != true || attRes["already_registered"] != false {
		t.Fatalf("unexpected attendance response: %v", attRes)
	}

	// 4. Replaying same ULID -> 200 OK already_registered=true
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":              ulid1,
		"record_id":       ulid1,
		"tag_uid":         "04112233445566",
		"entry_timestamp": time.Now().UTC().Format(time.RFC3339),
	})
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on ULID replay, got %d", resp.StatusCode)
	}
	resp.Body.Close()

	// 5. DNI fallback for unpaired student (Camila Sosa, 47100204) -> 201 Created
	ulid2 := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":        ulid2,
		"record_id": ulid2,
		"dni":       "47.100.204",
	})
	if resp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 on DNI attendance, got %d", resp.StatusCode)
	}
	resp.Body.Close()

	// 6. Unknown card -> 422 Unprocessable Entity
	ulid3 := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":      ulid3,
		"tag_uid": "DEADBEEF",
	})
	resp.Body.Close()
	if resp.StatusCode != http.StatusUnprocessableEntity {
		t.Fatalf("expected 422 on unknown card, got %d", resp.StatusCode)
	}

	// 7. 10-byte UID rejected with 400
	ulid4 := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":      ulid4,
		"tag_uid": "0102030405060708090A",
	})
	resp.Body.Close()
	if resp.StatusCode != http.StatusBadRequest {
		t.Fatalf("expected 400 on 10-byte UID, got %d", resp.StatusCode)
	}

	// 8. Mismatched id vs record_id -> 400
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":        ulid1,
		"record_id": ulid2,
		"dni":       "47100205",
	})
	resp.Body.Close()
	if resp.StatusCode != http.StatusBadRequest {
		t.Fatalf("expected 400 on mismatched id/record_id, got %d", resp.StatusCode)
	}

	// 9. Batch sync (/device/sync) mixed accepted + duplicated + rejected, and 413 limit
	ulid5 := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/sync", store.DemoTotemHallKey, map[string]any{
		"records": []map[string]any{
			{"id": ulid5, "dni": "47100205", "recorded_at": time.Now().UTC().Format(time.RFC3339)},
			{"id": ulid1, "tag_uid": "04112233445566", "recorded_at": time.Now().UTC().Format(time.RFC3339)},
			{"id": domain.GenerateULID(time.Now().UTC()), "tag_uid": "CAFEBABE", "recorded_at": time.Now().UTC().Format(time.RFC3339)},
		},
	})
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on /device/sync, got %d", resp.StatusCode)
	}
	var syncRes domain.BatchSyncResult
	_ = json.NewDecoder(resp.Body).Decode(&syncRes)
	resp.Body.Close()
	if len(syncRes.Accepted) != 1 || len(syncRes.Duplicated) != 1 || len(syncRes.Rejected) != 1 {
		t.Fatalf("unexpected batch result: %+v", syncRes)
	}

	// Batch > MaxSyncBatch (3 in test server) -> 413
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/sync", store.DemoTotemHallKey, map[string]any{
		"records": []map[string]any{
			{"id": ulid1, "dni": "47100201"},
			{"id": ulid2, "dni": "47100202"},
			{"id": ulid3, "dni": "47100203"},
			{"id": ulid4, "dni": "47100204"},
		},
	})
	resp.Body.Close()
	if resp.StatusCode != http.StatusRequestEntityTooLarge {
		t.Fatalf("expected 413 when batch exceeds limit, got %d", resp.StatusCode)
	}
}

func TestPairingModeSSEAndCardReassignment(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	token := loginToken(t, ts.URL, "admin", "12345678")
	totemID := "30000000-0000-0000-0000-000000000001"

	// Connect SSE client
	sseResp, err := http.Get(ts.URL + "/api/events/stream?token=" + token)
	if err != nil {
		t.Fatalf("sse connect failed: %v", err)
	}
	defer sseResp.Body.Close()
	if sseResp.StatusCode != http.StatusOK {
		t.Fatalf("sse status = %d", sseResp.StatusCode)
	}

	eventsCh := make(chan string, 10)
	go func() {
		scanner := bufio.NewScanner(sseResp.Body)
		for scanner.Scan() {
			line := scanner.Text()
			if strings.HasPrefix(line, "event: ") {
				eventsCh <- strings.TrimPrefix(line, "event: ")
			}
		}
	}()

	// Switch totem to pairing mode
	modeBody, _ := json.Marshal(map[string]string{"mode": "pairing"})
	req, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/totems/"+totemID+"/mode", bytes.NewReader(modeBody))
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	resp, err := http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != http.StatusOK {
		t.Fatalf("set pairing mode failed: %v", err)
	}
	resp.Body.Close()

	// Reader polls /device/status and sees pairing
	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/status", store.DemoTotemHallKey, nil)
	var st map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&st)
	resp.Body.Close()
	if st["mode"] != "pairing" {
		t.Fatalf("expected pairing mode, got %v", st["mode"])
	}

	// Reader scans already-assigned card 04A1B2C3 -> 200 pairing_scanned + previous_owner
	ulidScan := domain.GenerateULID(time.Now().UTC())
	resp = doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id":      ulidScan,
		"tag_uid": "04A1B2C3",
	})
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 pairing_scanned, got %d", resp.StatusCode)
	}
	var scanRes map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&scanRes)
	resp.Body.Close()
	if scanRes["status"] != "pairing_scanned" || scanRes["previous_owner"] == nil {
		t.Fatalf("expected pairing_scanned with previous_owner, got %v", scanRes)
	}

	// Assigning same UID to Camila Sosa without force_reassign -> 409 Conflict
	camilaID := "20000000-0000-0000-0000-000000000004"
	assignBody, _ := json.Marshal(map[string]any{"nfc_uid": "04A1B2C3", "force_reassign": false, "device_id": totemID})
	req, _ = http.NewRequest(http.MethodPut, ts.URL+"/api/students/"+camilaID+"/card", bytes.NewReader(assignBody))
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	resp, _ = http.DefaultClient.Do(req)
	resp.Body.Close()
	if resp.StatusCode != http.StatusConflict {
		t.Fatalf("expected 409 on duplicate card assign, got %d", resp.StatusCode)
	}

	// Assigning with force_reassign: true -> 200 OK
	assignForceBody, _ := json.Marshal(map[string]any{"nfc_uid": "04A1B2C3", "force_reassign": true, "device_id": totemID})
	req, _ = http.NewRequest(http.MethodPut, ts.URL+"/api/students/"+camilaID+"/card", bytes.NewReader(assignForceBody))
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	resp, _ = http.DefaultClient.Do(req)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on forced card reassign, got %d", resp.StatusCode)
	}

	// Verify SSE events arrived (device_heartbeat also fires on status/attendance calls)
	seen := map[string]bool{}
	deadline := time.After(2 * time.Second)
	for !(seen["device_mode_changed"] && seen["card_scanned"] && seen["pairing_success"]) {
		select {
		case ev := <-eventsCh:
			seen[ev] = true
		case <-deadline:
			t.Fatalf("timed out waiting for SSE events, seen: %v", seen)
		}
	}
}

func TestTotemLifecycleSimulationAndExport(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	token := loginToken(t, ts.URL, "admin", "12345678")

	authedReq := func(method, path string, payload any) *http.Response {
		var buf bytes.Buffer
		if payload != nil {
			_ = json.NewEncoder(&buf).Encode(payload)
		}
		req, _ := http.NewRequest(method, ts.URL+path, &buf)
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatalf("request %s %s failed: %v", method, path, err)
		}
		return resp
	}

	// Create totem and get one-time API key
	resp := authedReq(http.MethodPost, "/api/totems", map[string]string{
		"name":     "Tótem Anexo",
		"location": "Entrada Lateral",
	})
	if resp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 creating totem, got %d", resp.StatusCode)
	}
	var created domain.CreatedTotem
	_ = json.NewDecoder(resp.Body).Decode(&created)
	resp.Body.Close()
	if !strings.HasPrefix(created.APIKey, "aam_") {
		t.Fatalf("expected aam_ api key prefix, got %q", created.APIKey)
	}

	// Simulate DNI scan on the new totem for unpaid/unpaired student Thiago Medina (47100205)
	resp = authedReq(http.MethodPost, "/api/totems/"+created.Totem.ID+"/simulate-scan", map[string]string{
		"dni": "47100205",
	})
	if resp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 on simulate-scan, got %d", resp.StatusCode)
	}
	resp.Body.Close()

	// Revoke totem -> /device/health must return 403
	resp = authedReq(http.MethodPost, "/api/totems/"+created.Totem.ID+"/revoke", nil)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 revoking totem, got %d", resp.StatusCode)
	}
	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/health", created.APIKey, nil)
	resp.Body.Close()
	if resp.StatusCode != http.StatusForbidden {
		t.Fatalf("expected 403 for revoked totem, got %d", resp.StatusCode)
	}

	// Rotate key -> old key fails (401), new key works (200)
	resp = authedReq(http.MethodPost, "/api/totems/"+created.Totem.ID+"/rotate-key", nil)
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 rotating key, got %d", resp.StatusCode)
	}
	var rotated domain.CreatedTotem
	_ = json.NewDecoder(resp.Body).Decode(&rotated)
	resp.Body.Close()

	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/health", created.APIKey, nil)
	resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401 for old rotated key, got %d", resp.StatusCode)
	}
	resp = doDeviceReq(t, http.MethodGet, ts.URL+"/device/health", rotated.APIKey, nil)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 for new rotated key, got %d", resp.StatusCode)
	}

	// Dashboard summary reflects online totem & attendance counts
	resp = authedReq(http.MethodGet, "/api/dashboard/summary", nil)
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 summary, got %d", resp.StatusCode)
	}
	var summary domain.DashboardSummary
	_ = json.NewDecoder(resp.Body).Decode(&summary)
	resp.Body.Close()
	if summary.OnlineTotems < 1 || summary.TotalStudents != 12 {
		t.Fatalf("unexpected dashboard summary: %+v", summary)
	}

	// Exportar asistencia en Excel (.xlsx real: un zip Office Open XML).
	resp = authedReq(http.MethodGet, "/api/attendance/export.xlsx", nil)
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 xlsx export, got %d", resp.StatusCode)
	}
	buf := new(bytes.Buffer)
	_, _ = buf.ReadFrom(resp.Body)
	resp.Body.Close()
	if ct := resp.Header.Get("Content-Type"); ct != "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" {
		t.Fatalf("content-type inesperado: %s", ct)
	}
	if cd := resp.Header.Get("Content-Disposition"); !strings.Contains(cd, ".xlsx") || strings.Contains(cd, ".csv") {
		t.Fatalf("nombre de archivo inesperado: %s", cd)
	}
	if !bytes.HasPrefix(buf.Bytes(), []byte("PK")) {
		t.Fatal("la exportación no es un .xlsx (zip)")
	}
	if r := authedReq(http.MethodGet, "/api/attendance/export.csv", nil); r.StatusCode == http.StatusOK {
		t.Fatal("ya no debería existir la exportación CSV")
	}
}
