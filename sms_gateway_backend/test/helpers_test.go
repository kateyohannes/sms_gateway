package test

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/go-chi/chi/v5"
)

// enrollDevice runs the real enrollment flow — an admin creates a one-time code,
// the "phone" redeems it — and returns the device token and gateway secret.
func enrollDevice(t *testing.T, r *chi.Mux, id, ip string, port int) (token, gatewaySecret string) {
	t.Helper()
	code, res := apiCall(t, r, http.MethodPost, "/v1/devices/enrollments", map[string]any{"name": id, "ttl_minutes": 10})
	if code != http.StatusCreated {
		t.Fatalf("create enrollment: %d %v", code, res)
	}
	enrollCode := res["data"].(map[string]any)["code"].(string)
	code, res = apiCallAs(t, r, "", http.MethodPost, "/v1/devices/enroll", map[string]any{
		"code": enrollCode, "id": id, "ip_address": ip, "port": port,
	})
	if code != http.StatusCreated {
		t.Fatalf("enroll %s: %d %v", id, code, res)
	}
	d := res["data"].(map[string]any)
	return d["device_token"].(string), d["gateway_secret"].(string)
}

// apiCallAs calls the API as a device (Bearer device token); token "" sends no credentials.
func apiCallAs(t *testing.T, r *chi.Mux, token, method, path string, body any, headers ...string) (int, map[string]any) {
	t.Helper()
	var rdr io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rdr = bytes.NewReader(b)
	}
	req := httptest.NewRequest(method, path, rdr)
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	for i := 0; i+1 < len(headers); i += 2 {
		req.Header.Set(headers[i], headers[i+1])
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	var out map[string]any
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out
}
