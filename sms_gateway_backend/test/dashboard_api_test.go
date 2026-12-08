package test

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/go-chi/chi/v5"
)

func apiCall(t *testing.T, r *chi.Mux, method, path string, body any, headers ...string) (int, map[string]any) {
	t.Helper()
	var rdr io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rdr = bytes.NewReader(b)
	}
	req := httptest.NewRequest(method, path, rdr)
	req.Header.Set("X-API-Key", "test_api_key_123")
	req.Header.Set("Content-Type", "application/json")
	for i := 0; i+1 < len(headers); i += 2 {
		req.Header.Set(headers[i], headers[i+1])
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	var out map[string]any
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out
}

func TestBatchSendQueuesValidAndReportsInvalid(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	code, res := apiCall(t, r, http.MethodPost, "/v1/sms/batch", map[string]any{
		"defaults": map[string]any{"sim": 2, "priority": "low"},
		"messages": []map[string]any{
			{"to": "+251911000001", "message": "Hi Abebe"},
			{"to": "", "message": "missing number"},
			{"to": "+254700000002", "message": "Hi Wanjiru", "sim": 1},
			{"to": "+254700000003", "message": "bad cb", "callback_url": "ftp://example.com/cb"},
		},
	})
	if code != http.StatusCreated {
		t.Fatalf("status %d: %v", code, res)
	}
	data := res["data"].(map[string]any)
	if data["accepted"].(float64) != 2 || data["rejected"].(float64) != 2 {
		t.Fatalf("accepted/rejected = %v/%v", data["accepted"], data["rejected"])
	}
	results := data["results"].([]any)
	if r1 := results[1].(map[string]any); r1["status"] != "REJECTED" || r1["error"] == "" {
		t.Fatalf("item 1 should be rejected: %v", r1)
	}
	id0 := results[0].(map[string]any)["id"].(string)

	_, got := apiCall(t, r, http.MethodGet, "/v1/sms/"+id0, nil)
	m := got["data"].(map[string]any)
	if m["status"] != "QUEUED" || m["sim_slot"].(float64) != 2 || m["priority"] != "low" {
		t.Fatalf("queued message = %v", m)
	}

	if code, _ := apiCall(t, r, http.MethodPost, "/v1/sms/batch", map[string]any{"messages": []any{}}); code != http.StatusBadRequest {
		t.Fatalf("empty batch should be 400, got %d", code)
	}
	big := make([]map[string]any, 1001)
	for i := range big {
		big[i] = map[string]any{"to": "+251911000001", "message": "x"}
	}
	if code, _ := apiCall(t, r, http.MethodPost, "/v1/sms/batch", map[string]any{"messages": big}); code != http.StatusBadRequest {
		t.Fatalf("oversized batch should be 400, got %d", code)
	}
}

func TestRetryOnlyForFailedOrQueued(t *testing.T) {
	r, _, _, _ := setupTestServer(t)
	tok, _ := enrollDevice(t, r, "dev_retry", "127.0.0.1", 1)

	apiCallAs(t, r, tok, http.MethodPost, "/v1/webhooks/mobile/outbound", map[string]any{"id": "sms_done", "to": "+251911000001", "message": "hi", "status": "DELIVERED"})
	apiCallAs(t, r, tok, http.MethodPost, "/v1/webhooks/mobile/outbound", map[string]any{"id": "sms_bad", "to": "+251911000001", "message": "hi", "status": "FAILED"})

	if code, res := apiCall(t, r, http.MethodPost, "/v1/sms/sms_done/retry", nil); code != http.StatusConflict {
		t.Fatalf("retrying a delivered message should be 409, got %d %v", code, res)
	}
	if code, _ := apiCall(t, r, http.MethodPost, "/v1/sms/nope/retry", nil); code != http.StatusNotFound {
		t.Fatalf("unknown id should be 404, got %d", code)
	}
	// No device online → the retry is accepted and queued as a new message.
	code, res := apiCall(t, r, http.MethodPost, "/v1/sms/sms_bad/retry", nil)
	if code != http.StatusOK {
		t.Fatalf("retrying a failed message should succeed, got %d %v", code, res)
	}
	if id := res["data"].(map[string]any)["id"]; id == "sms_bad" {
		t.Fatal("retry should create a new message id")
	}

	// Retrying a still-QUEUED message expedites it in place: no second copy.
	_, q := apiCall(t, r, http.MethodPost, "/v1/sms", map[string]any{"to": "+251911000009", "message": "queued"})
	qid := q["data"].(map[string]any)["id"].(string)
	code, res = apiCall(t, r, http.MethodPost, "/v1/sms/"+qid+"/retry", nil)
	if code != http.StatusOK || res["data"].(map[string]any)["id"] != qid || res["data"].(map[string]any)["status"] != "QUEUED" {
		t.Fatalf("retrying a queued message should return the same queued message, got %d %v", code, res)
	}
	_, list := apiCall(t, r, http.MethodGet, "/v1/sms?recipient=251911000009", nil)
	if n := len(list["data"].([]any)); n != 1 {
		t.Fatalf("retrying a queued message created %d messages, want 1", n)
	}
}

func TestInboundRecordsAuthenticatedDevice(t *testing.T) {
	r, _, _, _ := setupTestServer(t)
	tok, _ := enrollDevice(t, r, "dev_pixel", "127.0.0.1", 1)

	// The device token decides which device received it; a spoofed header is ignored.
	apiCallAs(t, r, tok, http.MethodPost, "/v1/webhooks/mobile/incoming",
		map[string]any{"id": "in_1", "sender": "+251922555812", "body": "hello", "timestamp": time.Now().UnixMilli(), "sim_slot": 2},
		"X-Device-ID", "someone_else")
	_, res := apiCall(t, r, http.MethodGet, "/v1/inbound", nil)
	item := res["data"].([]any)[0].(map[string]any)
	if item["device_id"] != "dev_pixel" || item["sim_slot"].(float64) != 2 {
		t.Fatalf("inbound = %v", item)
	}
}

func TestAnalyticsAndConversationsEndpoints(t *testing.T) {
	r, _, _, _ := setupTestServer(t)
	tok, _ := enrollDevice(t, r, "dev_analytics", "127.0.0.1", 1)

	apiCallAs(t, r, tok, http.MethodPost, "/v1/webhooks/mobile/outbound", map[string]any{"id": "sms_1", "to": "+251911000001", "message": "Your code is 1234", "status": "DELIVERED", "latency_ms": 420})
	apiCallAs(t, r, tok, http.MethodPost, "/v1/webhooks/mobile/incoming", map[string]any{"id": "in_1", "sender": "+251911000001", "body": "thanks", "timestamp": time.Now().UnixMilli()})

	code, res := apiCall(t, r, http.MethodGet, "/v1/analytics/summary?tz_offset=180", nil)
	if code != http.StatusOK {
		t.Fatalf("summary status %d %v", code, res)
	}
	d := res["data"].(map[string]any)
	totals := d["totals"].(map[string]any)
	if totals["total"].(float64) != 1 || totals["confirmed"].(float64) != 1 || totals["p50_ms"].(float64) != 420 || d["inbound"].(float64) != 1 {
		t.Fatalf("summary = %v", d)
	}

	for _, bad := range []string{"from=yesterday", "tz_offset=9999", "from=2026-12-08T00:00:00Z&to=2026-12-01T00:00:00Z"} {
		if code, _ := apiCall(t, r, http.MethodGet, "/v1/analytics/summary?"+bad, nil); code != http.StatusBadRequest {
			t.Fatalf("%s should be 400, got %d", bad, code)
		}
	}

	code, res = apiCall(t, r, http.MethodGet, "/v1/conversations?filter=awaiting", nil)
	if code != http.StatusOK {
		t.Fatalf("conversations status %d", code)
	}
	list := res["data"].(map[string]any)
	if list["total"].(float64) != 1 || res["meta"].(map[string]any)["pagination"] == nil {
		t.Fatalf("conversations = %v", res)
	}

	code, res = apiCall(t, r, http.MethodGet, "/v1/conversations/%2B251911000001", nil)
	if code != http.StatusOK {
		t.Fatalf("thread status %d %v", code, res)
	}
	if n := len(res["data"].(map[string]any)["entries"].([]any)); n != 2 {
		t.Fatalf("thread entries = %d", n)
	}
	if code, _ := apiCall(t, r, http.MethodGet, "/v1/conversations/%2B1555000000", nil); code != http.StatusNotFound {
		t.Fatalf("unknown thread should be 404, got %d", code)
	}
	if code, _ := apiCall(t, r, http.MethodGet, "/v1/conversations?filter=bogus", nil); code != http.StatusBadRequest {
		t.Fatalf("bad filter should be 400, got %d", code)
	}
}

func TestSSEFramesCarryTimestamp(t *testing.T) {
	r, _, _, hub := setupTestServer(t)
	srv := httptest.NewServer(r)
	defer srv.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, srv.URL+"/v1/events/stream?topic=all", nil)
	req.Header.Set("X-API-Key", "test_api_key_123")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()

	sc := bufio.NewScanner(resp.Body)
	// Wait for the connected event before broadcasting.
	for sc.Scan() && !strings.HasPrefix(sc.Text(), "data:") {
	}
	hub.Broadcast("test.ping", "all", map[string]string{"hello": "world"})

	var sawEvent bool
	for sc.Scan() {
		line := sc.Text()
		if line == "event: test.ping" {
			sawEvent = true
			continue
		}
		if sawEvent && strings.HasPrefix(line, "ts: ") {
			if _, err := time.Parse(time.RFC3339Nano, strings.TrimPrefix(line, "ts: ")); err != nil {
				t.Fatalf("bad ts %q: %v", line, err)
			}
			return
		}
		if sawEvent && strings.HasPrefix(line, "data:") {
			t.Fatal("data line arrived without a preceding ts line")
		}
	}
	t.Fatalf("stream ended before the event arrived: %v", sc.Err())
}
