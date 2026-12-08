package test

import (
	"encoding/json"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"sms_gateway_backend/config"
)

func eventually(t *testing.T, timeout time.Duration, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatalf("timed out after %v waiting for %s", timeout, what)
}

// fakePhone accepts dispatches and counts them.
func fakePhone(t *testing.T) (host string, port int, hits *atomic.Int32) {
	t.Helper()
	hits = &atomic.Int32{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var in map[string]any
		_ = json.NewDecoder(r.Body).Decode(&in)
		hits.Add(1)
		_ = json.NewEncoder(w).Encode(map[string]any{"success": true, "messageId": in["message_id"], "status": "SENT", "simUsed": "SIM 1 - Test"})
	}))
	t.Cleanup(srv.Close)
	h, p, _ := net.SplitHostPort(srv.Listener.Addr().String())
	port, _ = strconv.Atoi(p)
	return h, port, hits
}

// A message queued while no phone is online is dispatched by the sms_dispatch
// worker once a phone registers — no device pull needed.
func TestQueuedMessageIsDispatchedByWorkerWhenDeviceAppears(t *testing.T) {
	app := newTestApp(t, t.TempDir(), nil)
	r := app.Router()

	code, res := apiCall(t, r, http.MethodPost, "/v1/sms", map[string]any{"to": "+251911000001", "message": "wait for a phone"})
	if code != http.StatusCreated || res["data"].(map[string]any)["status"] != "QUEUED" {
		t.Fatalf("expected QUEUED, got %d %v", code, res)
	}
	id := res["data"].(map[string]any)["id"].(string)

	host, port, hits := fakePhone(t)
	apiCall(t, r, http.MethodPost, "/v1/devices/register", map[string]any{"id": "dev_worker", "ip_address": host, "port": port})

	eventually(t, 15*time.Second, "worker to dispatch the queued message", func() bool {
		m, err := app.SmsService().GetByID(t.Context(), id)
		return err == nil && m.Status == "SENT"
	})
	if hits.Load() != 1 {
		t.Fatalf("phone received %d dispatches, want exactly 1", hits.Load())
	}
	m, _ := app.SmsService().GetByID(t.Context(), id)
	if m.DeviceID != "dev_worker" || m.SimUsed != "SIM 1 - Test" {
		t.Fatalf("dispatched message = %+v", m)
	}
}

// Batch-queued messages are all delivered by the worker pool.
func TestBatchIsDrainedByWorkers(t *testing.T) {
	app := newTestApp(t, t.TempDir(), nil)
	r := app.Router()
	host, port, hits := fakePhone(t)
	apiCall(t, r, http.MethodPost, "/v1/devices/register", map[string]any{"id": "dev_batch", "ip_address": host, "port": port})

	msgs := []map[string]any{}
	for i := 0; i < 20; i++ {
		msgs = append(msgs, map[string]any{"to": "+25491100" + strconv.Itoa(1000+i), "message": "batch " + strconv.Itoa(i)})
	}
	if code, res := apiCall(t, r, http.MethodPost, "/v1/sms/batch", map[string]any{"messages": msgs}); code != http.StatusCreated {
		t.Fatalf("batch: %d %v", code, res)
	}
	eventually(t, 15*time.Second, "all 20 batch messages to be sent", func() bool {
		_, res := apiCall(t, r, http.MethodGet, "/v1/sms?status=SENT&per_page=100", nil)
		return int(res["meta"].(map[string]any)["pagination"].(map[string]any)["total"].(float64)) == 20
	})
	if hits.Load() != 20 {
		t.Fatalf("phone received %d dispatches, want 20 (no duplicates)", hits.Load())
	}
}

func TestQueueManagementAPI(t *testing.T) {
	r := newTestApp(t, t.TempDir(), nil).Router()

	code, res := apiCall(t, r, http.MethodGet, "/v1/queues", nil)
	if code != http.StatusOK {
		t.Fatalf("list queues: %d", code)
	}
	names := []string{}
	for _, q := range res["data"].([]any) {
		names = append(names, q.(map[string]any)["name"].(string))
	}
	if strings.Join(names, ",") != "sms_dispatch,callback_deliver" {
		t.Fatalf("queues = %v", names)
	}

	code, res = apiCall(t, r, http.MethodPatch, "/v1/queues/sms_dispatch", map[string]any{"concurrency": 7, "paused": true})
	q := res["data"].(map[string]any)
	if code != http.StatusOK || q["concurrency"].(float64) != 7 || q["paused"] != true {
		t.Fatalf("patch = %d %v", code, res)
	}
	if code, res = apiCall(t, r, http.MethodPost, "/v1/queues/sms_dispatch/resume", nil); res["data"].(map[string]any)["paused"] != false {
		t.Fatalf("resume = %d %v", code, res)
	}
	if code, _ := apiCall(t, r, http.MethodPatch, "/v1/queues/sms_dispatch", map[string]any{"concurrency": 0}); code != http.StatusBadRequest {
		t.Fatalf("concurrency 0 should be 400, got %d", code)
	}
	if code, _ := apiCall(t, r, http.MethodGet, "/v1/queues/nope", nil); code != http.StatusNotFound {
		t.Fatalf("unknown queue should be 404, got %d", code)
	}
	if code, res := apiCall(t, r, http.MethodGet, "/v1/queues/dead", nil); code != http.StatusOK || len(res["data"].([]any)) != 0 {
		t.Fatalf("dead letters = %d %v", code, res)
	}
	if code, _ := apiCall(t, r, http.MethodPost, "/v1/queues/dead/999/retry", nil); code != http.StatusNotFound {
		t.Fatalf("retry missing dead letter should be 404, got %d", code)
	}

	code, res = apiCall(t, r, http.MethodGet, "/v1/system", nil)
	sys := res["data"].(map[string]any)
	if code != http.StatusOK || sys["nats"].(map[string]any)["connected"] != true || sys["database"] == nil || sys["cache"] == nil {
		t.Fatalf("system = %d %v", code, res)
	}
}

// Data lives in SQLite and survives a restart; restored devices come back OFFLINE.
func TestDataSurvivesRestart(t *testing.T) {
	dir := t.TempDir()
	first := newTestApp(t, dir, nil)
	apiCall(t, first.Router(), http.MethodPost, "/v1/webhooks/mobile/outbound", map[string]any{"id": "sms_keep", "to": "+251911000002", "message": "persist me", "status": "DELIVERED"})
	apiCall(t, first.Router(), http.MethodPost, "/v1/webhooks/mobile/incoming", map[string]any{"id": "in_keep", "sender": "+251911000002", "body": "reply", "timestamp": time.Now().UnixMilli()})
	first.Close()

	second := newTestApp(t, dir, nil)
	if code, res := apiCall(t, second.Router(), http.MethodGet, "/v1/sms/sms_keep", nil); code != http.StatusOK || res["data"].(map[string]any)["status"] != "DELIVERED" {
		t.Fatalf("message after restart: %d %v", code, res)
	}
	if _, res := apiCall(t, second.Router(), http.MethodGet, "/v1/inbound", nil); len(res["data"].([]any)) != 1 {
		t.Fatalf("inbound after restart: %v", res)
	}
}

// The old JSON snapshot is imported into SQLite once and renamed.
func TestLegacyJSONImport(t *testing.T) {
	dir := t.TempDir()
	legacy := filepath.Join(dir, "state.json")
	snap := map[string]any{
		"sms": []map[string]any{
			{"id": "sms_old_1", "recipient": "+251911000003", "body": "old", "status": "DELIVERED", "sim_slot": 1, "priority": "high", "latency_ms": 300, "created_at": "2026-11-01T10:00:00Z", "updated_at": "2026-11-01T10:00:01Z"},
			{"id": "sms_old_2", "recipient": "+251911000004", "body": "still queued", "status": "QUEUED", "sim_slot": 1, "priority": "high", "latency_ms": 0, "created_at": "2026-11-01T11:00:00Z", "updated_at": "2026-11-01T11:00:00Z"},
		},
		"devices": []map[string]any{{"id": "dev_old", "name": "Old phone", "ip_address": "10.0.0.5", "port": 8080, "status": "ONLINE", "sim_slots": []any{}}},
		"inbound": []map[string]any{{"id": "in_old", "sender": "+251911000003", "body": "thanks", "timestamp": 1761991200000}},
	}
	b, _ := json.Marshal(snap)
	if err := os.WriteFile(legacy, b, 0o600); err != nil {
		t.Fatal(err)
	}

	app := newTestApp(t, dir, func(c *config.Config) { c.LegacyDataFile = legacy })
	r := app.Router()
	if _, err := os.Stat(legacy); !os.IsNotExist(err) {
		t.Fatal("legacy file should have been renamed after import")
	}
	if matches, _ := filepath.Glob(legacy + ".imported-*"); len(matches) != 1 {
		t.Fatalf("renamed legacy file not found: %v", matches)
	}
	if _, res := apiCall(t, r, http.MethodGet, "/v1/sms?per_page=10", nil); res["meta"].(map[string]any)["pagination"].(map[string]any)["total"].(float64) != 2 {
		t.Fatalf("imported sms: %v", res)
	}
	_, res := apiCall(t, r, http.MethodGet, "/v1/devices/dev_old", nil)
	if res["data"].(map[string]any)["status"] != "OFFLINE" {
		t.Fatalf("imported device should be OFFLINE until it heartbeats: %v", res)
	}
	if _, res := apiCall(t, r, http.MethodGet, "/v1/conversations/%2B251911000003", nil); len(res["data"].(map[string]any)["entries"].([]any)) != 2 {
		t.Fatalf("imported thread: %v", res)
	}
}

// A callback the customer's server rejects (4xx) is dead-lettered with its reason
// instead of being silently counted as delivered, and can be retried via the API.
func TestRejectedCallbackIsDeadLetteredAndRetryable(t *testing.T) {
	app := newTestApp(t, t.TempDir(), nil)
	r := app.Router()
	host, port, _ := fakePhone(t)
	apiCall(t, r, http.MethodPost, "/v1/devices/register", map[string]any{"id": "dev_cb", "ip_address": host, "port": port})

	var hooks atomic.Int32
	receiver := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		hooks.Add(1)
		w.WriteHeader(http.StatusForbidden)
	}))
	defer receiver.Close()

	_, res := apiCall(t, r, http.MethodPost, "/v1/sms", map[string]any{"to": "+251911000077", "message": "cb", "callback_url": receiver.URL + "/hook"})
	id := res["data"].(map[string]any)["id"].(string)
	apiCall(t, r, http.MethodPost, "/v1/webhooks/mobile/status", map[string]any{"id": id, "status": "DELIVERED"})

	var dead []any
	eventually(t, 10*time.Second, "rejected callback to reach dead letters", func() bool {
		_, res := apiCall(t, r, http.MethodGet, "/v1/queues/dead?queue=callback_deliver", nil)
		dead = res["data"].([]any)
		return len(dead) == 1
	})
	d := dead[0].(map[string]any)
	if !strings.Contains(d["error"].(string), "HTTP 403") || hooks.Load() != 1 {
		t.Fatalf("dead letter = %v, receiver hits = %d (4xx must not be retried)", d, hooks.Load())
	}

	deadID := strconv.Itoa(int(d["id"].(float64)))
	if code, res := apiCall(t, r, http.MethodPost, "/v1/queues/dead/"+deadID+"/retry", nil); code != http.StatusOK {
		t.Fatalf("retry dead letter: %d %v", code, res)
	}
	eventually(t, 10*time.Second, "retried callback to hit the receiver again", func() bool { return hooks.Load() == 2 })
}
