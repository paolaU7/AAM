package api_test

import (
	"encoding/base64"
	"io"
	"net/http"
	"testing"
	"time"

	"github.com/aam/backend/internal/domain"
	"github.com/aam/backend/internal/store"
)

const (
	demoCourse1 = "10000000-0000-0000-0000-000000000001" // 4to 1ra (Mateo Benítez, pulsera 04A1B2C3)
	demoCourse2 = "10000000-0000-0000-0000-000000000002"
)

func TestPreceptorPanelPermissionsAndFlows(t *testing.T) {
	ts, _, _ := setupTestServer(t)
	admin := loginToken(t, ts.URL, "admin", "12345678")
	prece := loginToken(t, ts.URL, "prece", "12345678")

	// Dirección asigna al preceptor solo el curso 1.
	_, me := apiCall(t, http.MethodGet, ts.URL+"/api/auth/me", prece, nil)
	preceID := me["id"].(string)
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/accounts/"+preceID+"/courses", admin,
		map[string]any{"course_ids": []string{demoCourse1}}); code != http.StatusOK {
		t.Fatalf("asignar curso: %d", code)
	}

	// Las rutas de administración quedan cerradas para preceptores.
	for _, path := range []string{"/api/students", "/api/attendance", "/api/courses", "/api/totems", "/api/dashboard/summary"} {
		if code, _ := apiCall(t, http.MethodGet, ts.URL+path, prece, nil); code != http.StatusForbidden {
			t.Fatalf("preceptor en %s debería dar 403, dio %d", path, code)
		}
	}

	// Solo ve su curso.
	_, list := apiCall(t, http.MethodGet, ts.URL+"/api/preceptor/courses", prece, nil)
	courses := list["courses"].([]any)
	if len(courses) != 1 || courses[0].(map[string]any)["id"] != demoCourse1 {
		t.Fatalf("debería ver solo su curso: %v", courses)
	}
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/preceptor/courses/"+demoCourse2+"/attendance", prece, nil); code != http.StatusForbidden {
		t.Fatalf("curso ajeno debería dar 403, dio %d", code)
	}

	// El tótem registra a Mateo; para el preceptor figura presente y automático.
	entry := time.Now().UTC().Truncate(time.Minute).Add(-time.Minute)
	resp := doDeviceReq(t, http.MethodPost, ts.URL+"/device/attendance", store.DemoTotemHallKey, map[string]any{
		"id": domain.GenerateULID(entry), "tag_uid": "04A1B2C3", "entry_timestamp": entry.Format(time.RFC3339)})
	resp.Body.Close()
	date := domain.AttendanceDateString(entry)
	_, day := apiCall(t, http.MethodGet, ts.URL+"/api/preceptor/courses/"+demoCourse1+"/attendance?date="+date, prece, nil)
	var mateo, sinRegistro map[string]any
	for _, x := range day["students"].([]any) {
		row := x.(map[string]any)
		if row["first_name"] == "Mateo" {
			mateo = row
		} else if row["record_id"] == nil && sinRegistro == nil {
			sinRegistro = row
		}
	}
	if mateo == nil || mateo["automatic"] != true || mateo["source"] != "nfc" {
		t.Fatalf("Mateo debería figurar con registro automático del tótem: %v", mateo)
	}
	if sinRegistro == nil || sinRegistro["status"] != "absent" {
		t.Fatalf("un alumno sin registro debería figurar ausente: %v", sinRegistro)
	}

	// Corrección manual: conserva el origen tótem y queda a nombre del preceptor.
	mateoID := mateo["student_id"].(string)
	code, row := apiCall(t, http.MethodPut, ts.URL+"/api/preceptor/courses/"+demoCourse1+"/attendance/"+mateoID, prece,
		map[string]any{"status": "late", "date": date})
	if code != http.StatusOK || row["status"] != "late" || row["automatic"] != false || row["source"] != "nfc" || row["modified_by"] == "" {
		t.Fatalf("corrección manual: %d %v", code, row)
	}
	// Alta manual de un alumno sin registro.
	otherID := sinRegistro["student_id"].(string)
	_, row = apiCall(t, http.MethodPut, ts.URL+"/api/preceptor/courses/"+demoCourse1+"/attendance/"+otherID, prece,
		map[string]any{"status": "present", "date": date})
	if row["source"] != "manual" || row["status"] != "present" {
		t.Fatalf("alta manual: %v", row)
	}
	// Alumnos de otros cursos: ni su ficha ni marcarlos a través del curso propio.
	const sofiaCurso2 = "20000000-0000-0000-0000-000000000006"
	if code, _ := apiCall(t, http.MethodPut, ts.URL+"/api/preceptor/courses/"+demoCourse1+"/attendance/"+sofiaCurso2, prece,
		map[string]any{"status": "present"}); code != http.StatusForbidden {
		t.Fatalf("marcar alumno de otro curso debería dar 403, dio %d", code)
	}
	if code, _ := apiCall(t, http.MethodGet, ts.URL+"/api/preceptor/students/"+sofiaCurso2, prece, nil); code != http.StatusForbidden {
		t.Fatalf("ficha de alumno de otro curso debería dar 403, dio %d", code)
	}

	// Ficha e historial.
	code, prof := apiCall(t, http.MethodGet, ts.URL+"/api/preceptor/students/"+mateoID, prece, nil)
	if code != http.StatusOK || prof["stats"].(map[string]any)["late"] != float64(1) {
		t.Fatalf("ficha: %d %v", code, prof)
	}

	// Retiro anticipado (una vez por día), sobre el alumno marcado presente recién.
	now := time.Now().In(domain.SchoolTZ).Format("15:04")
	today := domain.AttendanceDateString(time.Now().UTC())
	if date == today {
		mateoID = otherID
	}
	code, ed := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/students/"+mateoID+"/early-departures", prece,
		map[string]any{"time": now, "date": today, "reason": "Turno médico"})
	if code != http.StatusCreated || ed["reason"] != "Turno médico" {
		t.Fatalf("retiro: %d %v", code, ed)
	}
	if code, _ := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/students/"+mateoID+"/early-departures", prece,
		map[string]any{"time": now, "date": today, "reason": "Otra vez"}); code != http.StatusConflict {
		t.Fatalf("segundo retiro del día debería dar 409, dio %d", code)
	}

	// Certificado médico con archivo.
	png := []byte{0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A}
	code, cert := apiCall(t, http.MethodPost, ts.URL+"/api/preceptor/students/"+mateoID+"/certificates", prece, map[string]any{
		"start_date": date, "end_date": date, "notes": "Reposo", "file_name": "cert.png", "content_type": "image/png",
		"file_base64": base64.StdEncoding.EncodeToString(png)})
	if code != http.StatusCreated || cert["has_file"] != true {
		t.Fatalf("certificado: %d %v", code, cert)
	}
	req, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/preceptor/certificates/"+cert["id"].(string)+"/file", nil)
	req.Header.Set("Authorization", "Bearer "+prece)
	fileResp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	body, _ := io.ReadAll(fileResp.Body)
	fileResp.Body.Close()
	if fileResp.StatusCode != http.StatusOK || len(body) != len(png) {
		t.Fatalf("descargar archivo: %d %d bytes", fileResp.StatusCode, len(body))
	}

	// Pulsera desde el panel del preceptor.
	if code, s := apiCall(t, http.MethodPut, ts.URL+"/api/preceptor/students/"+otherID+"/bracelet", prece,
		map[string]any{"nfc_uid": "04:aa:bb:cc:dd:ee:01"}); code != http.StatusOK || s["nfc_uid"] != "04AABBCCDDEE01" {
		t.Fatalf("vincular pulsera: %d %v", code, s)
	}
}
