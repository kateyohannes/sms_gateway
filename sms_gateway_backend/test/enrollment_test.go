package test

import (
	"bufio"
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/go-chi/chi/v5"
)

func newCode(t *testing.T, r *chi.Mux, ttlMinutes int) (id, code string) {
	t.Helper()
	c, res := apiCall(t, r, http.MethodPost, "/v1/devices/enrollments", map[string]any{"name": "Shop phone", "ttl_minutes": ttlMinutes})
	if c != http.StatusCreated {
		t.Fatalf("create enrollment: %d %v", c, res)
	}
	d := res["data"].(map[string]any)
	return d["id"].(string), d["code"].(string)
}

func enroll(t *testing.T, r *chi.Mux, code, id string) (int, map[string]any) {
	t.Helper()
	return apiCallAs(t, r, "", http.MethodPost, "/v1/devices/enroll", map[string]any{"code": code, "id": id, "ip_address": "127.0.0.1", "port": 1})
}

func TestEnrollmentCodeIsOneTimeAndForgiving(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	_, code := newCode(t, r, 30)
	if len(code) != 14 || strings.Count(code, "-") != 2 {
		t.Fatalf("code format = %q, want XXXX-XXXX-XXXX", code)
	}
	// Lower case, no dashes and O-for-0 typos are accepted.
	typed := strings.ToLower(strings.ReplaceAll(code, "-", ""))
	typed = strings.ReplaceAll(typed, "0", "o")
	c, res := enroll(t, r, typed, "dev_a")
	if c != http.StatusCreated {
		t.Fatalf("enroll with typed code: %d %v", c, res)
	}
	d := res["data"].(map[string]any)
	if !strings.HasPrefix(d["device_token"].(string), "gwd_") || !strings.HasPrefix(d["gateway_secret"].(string), "gws_") {
		t.Fatalf("credentials = %v", d)
	}
	if dev := d["device"].(map[string]any); dev["enrolled"] != true || dev["name"] != "Shop phone" {
		t.Fatalf("device = %v", dev)
	}

	// The same code cannot be used twice.
	if c, _ := enroll(t, r, code, "dev_b"); c != http.StatusUnauthorized {
		t.Fatalf("reusing a code should be 401, got %d", c)
	}

	// Listing never reveals codes; it shows status.
	_, list := apiCall(t, r, http.MethodGet, "/v1/devices/enrollments", nil)
	e := list["data"].([]any)[0].(map[string]any)
	if _, leaked := e["code"]; leaked || e["status"] != "USED" || e["device_id"] != "dev_a" {
		t.Fatalf("enrollment listing = %v", e)
	}
}

func TestRevokedEnrollmentAndRateLimit(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	id, code := newCode(t, r, 30)
	if c, _ := apiCall(t, r, http.MethodDelete, "/v1/devices/enrollments/"+id, nil); c != http.StatusOK {
		t.Fatalf("revoke enrollment: %d", c)
	}
	if c, _ := enroll(t, r, code, "dev_x"); c != http.StatusUnauthorized {
		t.Fatalf("revoked code should be 401, got %d", c)
	}
	if c, _ := apiCall(t, r, http.MethodPost, "/v1/devices/enrollments", map[string]any{"ttl_minutes": 60 * 24 * 30}); c != http.StatusBadRequest {
		t.Fatalf("ttl over 7 days should be 400, got %d", c)
	}

	// Guessing: after 10 wrong codes from one IP, even a valid code is refused for a while.
	for i := 0; i < 10; i++ {
		enroll(t, r, "AAAA-AAAA-AAAA", "dev_guess")
	}
	_, good := newCode(t, r, 30)
	if c, _ := enroll(t, r, good, "dev_late"); c != http.StatusTooManyRequests {
		t.Fatalf("after 10 failures expected 429, got %d", c)
	}
}

func TestDeviceTokenScopeRevokeAndReenroll(t *testing.T) {
	r, _, _, _ := setupTestServer(t)
	tokA, secretA := enrollDevice(t, r, "dev_a", "127.0.0.1", 1)
	tokB, secretB := enrollDevice(t, r, "dev_b", "127.0.0.1", 2)
	if secretA == secretB {
		t.Fatal("gateway secrets must differ per device")
	}

	// A device token can act only as its own device, and cannot reach admin endpoints.
	if c, _ := apiCallAs(t, r, tokA, http.MethodPost, "/v1/devices/heartbeat", map[string]any{"device_id": "dev_b"}); c != http.StatusForbidden {
		t.Fatalf("heartbeat as another device should be 403, got %d", c)
	}
	if c, _ := apiCallAs(t, r, tokA, http.MethodPost, "/v1/devices/register", map[string]any{"id": "dev_b", "ip_address": "1.2.3.4"}); c != http.StatusForbidden {
		t.Fatalf("register as another device should be 403, got %d", c)
	}
	if c, _ := apiCallAs(t, r, tokA, http.MethodPost, "/v1/devices/heartbeat", map[string]any{"battery_level": 50}); c != http.StatusOK {
		t.Fatalf("heartbeat without device_id should use the token's device, got %d", c)
	}
	// The phone app may read what it displays, but cannot send, manage or administer.
	for _, path := range []string{"/v1/sms?per_page=20", "/v1/metrics", "/v1/activities?limit=30"} {
		if c, _ := apiCallAs(t, r, tokA, http.MethodGet, path, nil); c != http.StatusOK {
			t.Fatalf("device read %s should be 200, got %d", path, c)
		}
	}
	for _, ep := range [][2]string{{http.MethodPost, "/v1/sms"}, {http.MethodPost, "/v1/devices/enrollments"}, {http.MethodGet, "/v1/queues"}, {http.MethodPost, "/v1/devices/dev_b/revoke"}} {
		if c, _ := apiCallAs(t, r, tokA, ep[0], ep[1], map[string]any{"to": "+1", "message": "x"}); c != http.StatusUnauthorized {
			t.Fatalf("device token on admin %s %s should be 401, got %d", ep[0], ep[1], c)
		}
	}

	// Revoke dev_a: its token stops working, dev_b is unaffected.
	_, res := apiCall(t, r, http.MethodPost, "/v1/devices/dev_a/revoke", nil)
	if dev := res["data"].(map[string]any); dev["enrolled"] != false || dev["status"] != "OFFLINE" {
		t.Fatalf("revoked device = %v", dev)
	}
	if c, _ := apiCallAs(t, r, tokA, http.MethodPost, "/v1/devices/heartbeat", map[string]any{}); c != http.StatusUnauthorized {
		t.Fatalf("revoked token should be 401, got %d", c)
	}
	if c, _ := apiCallAs(t, r, tokB, http.MethodPost, "/v1/devices/heartbeat", map[string]any{}); c != http.StatusOK {
		t.Fatalf("other device should keep working, got %d", c)
	}

	// Re-enrolling issues a new token; the gateway secret is derived, so it is stable per device.
	tokA2, secretA2 := enrollDevice(t, r, "dev_a", "127.0.0.1", 1)
	if tokA2 == tokA || secretA2 != secretA {
		t.Fatalf("re-enroll: new token expected (got same=%v), stable secret expected (same=%v)", tokA2 == tokA, secretA2 == secretA)
	}
	if c, _ := apiCallAs(t, r, tokA2, http.MethodPost, "/v1/devices/heartbeat", map[string]any{}); c != http.StatusOK {
		t.Fatalf("new token should work, got %d", c)
	}
}

func TestDeviceCanListenToEventStream(t *testing.T) {
	r, _, _, _ := setupTestServer(t)
	tok, _ := enrollDevice(t, r, "dev_sse", "127.0.0.1", 1)
	srv := httptest.NewServer(r)
	defer srv.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, srv.URL+"/v1/events/stream", nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("device SSE: HTTP %d", resp.StatusCode)
	}
	line, _ := bufio.NewReader(resp.Body).ReadString('\n')
	if !strings.HasPrefix(line, "event: connected") {
		t.Fatalf("first SSE line = %q", line)
	}
}

func TestDeviceVerifyEndpoint(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	// No token, a bogus token and the shared admin key are all "not tokenized".
	if c, _ := apiCallAs(t, r, "", http.MethodGet, "/v1/devices/verify", nil); c != http.StatusUnauthorized {
		t.Fatalf("no token: want 401, got %d", c)
	}
	if c, _ := apiCallAs(t, r, "gwd_bogus", http.MethodGet, "/v1/devices/verify", nil); c != http.StatusUnauthorized {
		t.Fatalf("bogus token: want 401, got %d", c)
	}
	if c, _ := apiCall(t, r, http.MethodGet, "/v1/devices/verify", nil); c != http.StatusUnauthorized {
		t.Fatalf("admin key: want 401, got %d", c)
	}

	_, code := newCode(t, r, 30)
	_, res := enroll(t, r, code, "dev_verify")
	token := res["data"].(map[string]any)["device_token"].(string)

	c, res := apiCallAs(t, r, token, http.MethodGet, "/v1/devices/verify", nil)
	if c != http.StatusOK {
		t.Fatalf("valid token: want 200, got %d %v", c, res)
	}
	if d := res["data"].(map[string]any); d["tokenized"] != true || d["device_id"] != "dev_verify" {
		t.Fatalf("verify data = %v", d)
	}

	// After revoke the same token is no longer tokenized.
	if c, _ := apiCall(t, r, http.MethodPost, "/v1/devices/dev_verify/revoke", nil); c != http.StatusOK {
		t.Fatalf("revoke: %d", c)
	}
	if c, _ := apiCallAs(t, r, token, http.MethodGet, "/v1/devices/verify", nil); c != http.StatusUnauthorized {
		t.Fatalf("revoked token: want 401, got %d", c)
	}
}
