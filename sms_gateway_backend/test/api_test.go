package test

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
	"time"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/config"
	"sms_gateway_backend/internal"
	deviceApp "sms_gateway_backend/internal/device/application"
	deviceDomain "sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/internal/queue"
	smsApp "sms_gateway_backend/internal/sms/application"
	smsDomain "sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/sse"
	"sms_gateway_backend/platform/logger"
)

func setupTestServer(t *testing.T) (*chi.Mux, *smsApp.SmsService, *deviceApp.DeviceService, *sse.Hub) {
	t.Helper()
	app := newTestApp(t, t.TempDir(), nil)
	return app.Router(), app.SmsService(), app.DeviceService(), app.Hub()
}

// newTestApp starts the full stack (SQLite file + embedded NATS) under dir.
// Reusing dir across calls simulates a restart.
func newTestApp(t *testing.T, dir string, mutate func(*config.Config)) *internal.App {
	t.Helper()
	cfg := config.Config{
		AppEnv:              "test",
		Port:                8080,
		APIKey:              "test_api_key_123",
		AllowedOrigins:      []string{"*"},
		LogLevel:            "debug",
		GatewayTimeout:      5 * time.Second,
		WebhookTimeout:      5 * time.Second,
		MaxRetries:          3,
		InboundRetention:    1000,
		DBPath:              filepath.Join(dir, "gateway.db"),
		NatsStoreDir:        filepath.Join(dir, "nats"),
		DispatchWorkers:     2,
		CallbackWorkers:     2,
		CallbackMaxAttempts: 3,
		CacheTTL:            30 * time.Second,
		// Test servers live on 127.0.0.1.
		AllowPrivateCallbacks: true,
	}
	if mutate != nil {
		mutate(&cfg)
	}
	app, err := internal.New(cfg, logger.Nop())
	if err != nil {
		t.Fatalf("new app: %v", err)
	}
	if err := app.Start(t.Context()); err != nil {
		t.Fatalf("start app: %v", err)
	}
	t.Cleanup(app.Close)
	return app
}

func TestHealthCheck(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", w.Code)
	}
}

func TestUnauthorizedWithoutAPIKey(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	req := httptest.NewRequest(http.MethodGet, "/v1/devices", nil)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected status 401, got %d", w.Code)
	}
}

func TestDeviceRegistrationAndHeartbeat(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	regPayload := map[string]any{
		"id":              "dev_pixel_9",
		"name":            "Pixel 9 Gateway",
		"ip_address":      "192.168.1.100",
		"port":            8080,
		"battery_level":   95,
		"signal_strength": "-75 dBm",
		"sim_slots": []map[string]any{
			{"slot_index": 1, "carrier_name": "Verizon", "is_default": true},
			{"slot_index": 2, "carrier_name": "T-Mobile", "is_default": false},
		},
	}
	body, _ := json.Marshal(regPayload)

	req := httptest.NewRequest(http.MethodPost, "/v1/devices/register", bytes.NewReader(body))
	req.Header.Set("X-API-Key", "test_api_key_123")
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("expected status 201, got %d. Body: %s", w.Code, w.Body.String())
	}

	// Send Heartbeat
	hbPayload := map[string]any{
		"device_id":       "dev_pixel_9",
		"battery_level":   92,
		"signal_strength": "-72 dBm",
		"uptime_sec":      3600,
	}
	hbBody, _ := json.Marshal(hbPayload)

	hbReq := httptest.NewRequest(http.MethodPost, "/v1/devices/heartbeat", bytes.NewReader(hbBody))
	hbReq.Header.Set("X-API-Key", "test_api_key_123")
	hbReq.Header.Set("Content-Type", "application/json")
	hbW := httptest.NewRecorder()
	r.ServeHTTP(hbW, hbReq)

	if hbW.Code != http.StatusOK {
		t.Fatalf("expected heartbeat 200, got %d", hbW.Code)
	}

	// List Devices
	listReq := httptest.NewRequest(http.MethodGet, "/v1/devices", nil)
	listReq.Header.Set("X-API-Key", "test_api_key_123")
	listW := httptest.NewRecorder()
	r.ServeHTTP(listW, listReq)

	if listW.Code != http.StatusOK {
		t.Fatalf("expected list 200, got %d", listW.Code)
	}
}

func TestSmsDispatchFlow(t *testing.T) {
	r, _, deviceService, _ := setupTestServer(t)

	// Register a mock device
	_, err := deviceService.Register(t.Context(), deviceApp.RegisterDeviceInput{
		ID:        "dev_mock_1",
		IPAddress: "127.0.0.1",
		Port:      8080,
		SimSlots: []deviceDomain.SimInfo{
			{SlotIndex: 1, CarrierName: "Test Carrier", IsDefault: true},
		},
	})
	if err != nil {
		t.Fatalf("failed to register device: %v", err)
	}

	// Send SMS
	smsPayload := map[string]any{
		"to":           "+15551234567",
		"message":      "Hello from SMS Gateway Test",
		"sim":          1,
		"priority":     "high",
		"callback_url": "https://example.com/callback",
	}
	body, _ := json.Marshal(smsPayload)

	req := httptest.NewRequest(http.MethodPost, "/v1/sms", bytes.NewReader(body))
	req.Header.Set("X-API-Key", "test_api_key_123")
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	// Since mock gateway port isn't listening, it will fail gracefully or record error
	if w.Code != http.StatusCreated && w.Code != http.StatusBadGateway {
		t.Fatalf("expected 201 or 502, got %d. Body: %s", w.Code, w.Body.String())
	}
}

func TestWebhookStatusUpdateAndIncomingSms(t *testing.T) {
	r, smsService, _, _ := setupTestServer(t)

	// Seed SMS record
	smsMsg, err := smsService.Send(t.Context(), smsApp.SendSmsInput{
		To:          "+15559876543",
		Message:     "Verification code 7891",
		SimSlot:     1,
		CallbackURL: "https://example.com/webhook",
	})
	if err != nil {
		t.Fatalf("failed to create initial SMS: %v", err)
	}

	// Send status webhook from mobile app
	statusPayload := map[string]any{
		"event":     "sms.status_update",
		"id":        smsMsg.ID,
		"recipient": smsMsg.Recipient,
		"status":    "DELIVERED",
		"timestamp": time.Now().UnixMilli(),
	}
	body, _ := json.Marshal(statusPayload)

	req := httptest.NewRequest(http.MethodPost, "/v1/webhooks/mobile/status", bytes.NewReader(body))
	req.Header.Set("X-API-Key", "test_api_key_123")
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d. Body: %s", w.Code, w.Body.String())
	}

	// Verify SMS record is now DELIVERED
	updatedMsg, err := smsService.GetByID(t.Context(), smsMsg.ID)
	if err != nil {
		t.Fatalf("failed to fetch message: %v", err)
	}
	if updatedMsg.Status != smsDomain.SmsStatusDelivered {
		t.Fatalf("expected DELIVERED status, got %s", updatedMsg.Status)
	}

	// Send incoming SMS from mobile app
	incomingPayload := map[string]any{
		"event":          "sms.received",
		"id":             "inc_test_101",
		"sender":         "+15550001111",
		"body":           "YES",
		"timestamp":      time.Now().UnixMilli(),
		"subscriptionId": 1,
	}
	incBody, _ := json.Marshal(incomingPayload)

	incReq := httptest.NewRequest(http.MethodPost, "/v1/webhooks/mobile/incoming", bytes.NewReader(incBody))
	incReq.Header.Set("X-API-Key", "test_api_key_123")
	incReq.Header.Set("Content-Type", "application/json")
	incW := httptest.NewRecorder()
	r.ServeHTTP(incW, incReq)

	if incW.Code != http.StatusCreated {
		t.Fatalf("expected incoming 201, got %d", incW.Code)
	}

	// Check /v1/inbound
	inboundReq := httptest.NewRequest(http.MethodGet, "/v1/inbound", nil)
	inboundReq.Header.Set("X-API-Key", "test_api_key_123")
	inboundW := httptest.NewRecorder()
	r.ServeHTTP(inboundW, inboundReq)

	if inboundW.Code != http.StatusOK {
		t.Fatalf("expected inbound 200, got %d", inboundW.Code)
	}
}

func TestMetricsEndpoint(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	req := httptest.NewRequest(http.MethodGet, "/v1/metrics", nil)
	req.Header.Set("X-API-Key", "test_api_key_123")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("expected metrics 200, got %d", w.Code)
	}
}

func TestRealtimeSSEAndActivities(t *testing.T) {
	r, _, _, sseHub := setupTestServer(t)

	// Broadcast test event
	sseHub.Broadcast("test.event", "sms", map[string]any{
		"foo": "bar",
	})

	// Check /v1/activities
	actReq := httptest.NewRequest(http.MethodGet, "/v1/activities", nil)
	actReq.Header.Set("X-API-Key", "test_api_key_123")
	actW := httptest.NewRecorder()
	r.ServeHTTP(actW, actReq)

	if actW.Code != http.StatusOK {
		t.Fatalf("expected activities 200, got %d", actW.Code)
	}

	// Broadcast custom event via endpoint
	customPayload := map[string]any{
		"type":  "sms.urgent_alert",
		"topic": "sms",
		"data":  map[string]any{"alert": "High load"},
	}
	customBytes, _ := json.Marshal(customPayload)

	bcReq := httptest.NewRequest(http.MethodPost, "/v1/events/broadcast", bytes.NewReader(customBytes))
	bcReq.Header.Set("X-API-Key", "test_api_key_123")
	bcReq.Header.Set("Content-Type", "application/json")
	bcW := httptest.NewRecorder()
	r.ServeHTTP(bcW, bcReq)

	if bcW.Code != http.StatusOK {
		t.Fatalf("expected broadcast 200, got %d", bcW.Code)
	}
}

func TestAuthMethodsAndPingEndpoints(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	// 1. Bearer token on GET /v1/devices
	bearerReq := httptest.NewRequest(http.MethodGet, "/v1/devices", nil)
	bearerReq.Header.Set("Authorization", "Bearer test_api_key_123")
	bearerW := httptest.NewRecorder()
	r.ServeHTTP(bearerW, bearerReq)
	if bearerW.Code != http.StatusOK {
		t.Fatalf("expected Bearer auth 200, got %d", bearerW.Code)
	}

	// 2. Basic Auth on POST /v1 (webhook ping on base URL)
	basicCreds := base64.StdEncoding.EncodeToString([]byte("gateway:test_api_key_123"))
	pingBody := []byte(`{"event":"gateway.ping","message":"probe"}`)
	basicReq := httptest.NewRequest(http.MethodPost, "/v1", bytes.NewReader(pingBody))
	basicReq.Header.Set("Authorization", "Basic "+basicCreds)
	basicReq.Header.Set("Content-Type", "application/json")
	basicW := httptest.NewRecorder()
	r.ServeHTTP(basicW, basicReq)
	if basicW.Code != http.StatusOK {
		t.Fatalf("expected Basic auth POST /v1 200, got %d: %s", basicW.Code, basicW.Body.String())
	}

	// 3. POST /v1/webhooks/test with X-API-Key
	testReq := httptest.NewRequest(http.MethodPost, "/v1/webhooks/test", bytes.NewReader(pingBody))
	testReq.Header.Set("X-API-Key", "test_api_key_123")
	testReq.Header.Set("Content-Type", "application/json")
	testW := httptest.NewRecorder()
	r.ServeHTTP(testW, testReq)
	if testW.Code != http.StatusOK {
		t.Fatalf("expected POST /v1/webhooks/test 200, got %d", testW.Code)
	}
}

func TestHeartbeatNotFoundAndOfflineAndPullFlow(t *testing.T) {
	app := newTestApp(t, t.TempDir(), nil)
	r := app.Router()

	// Heartbeat for unregistered device should return 404 so mobile re-registers
	hbPayload, _ := json.Marshal(map[string]any{
		"device_id":     "missing_dev",
		"battery_level": 80,
	})
	hbReq := httptest.NewRequest(http.MethodPost, "/v1/devices/heartbeat", bytes.NewReader(hbPayload))
	hbReq.Header.Set("X-API-Key", "test_api_key_123")
	hbReq.Header.Set("Content-Type", "application/json")
	hbW := httptest.NewRecorder()
	r.ServeHTTP(hbW, hbReq)
	if hbW.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for unknown device heartbeat, got %d", hbW.Code)
	}

	// Enqueue an SMS while no device is registered -> QUEUED
	smsPayload, _ := json.Marshal(map[string]any{
		"to":       "+15551112222",
		"message":  "Queued for pull",
		"sim":      1,
		"priority": "high",
	})
	smsReq := httptest.NewRequest(http.MethodPost, "/v1/sms", bytes.NewReader(smsPayload))
	smsReq.Header.Set("X-API-Key", "test_api_key_123")
	smsReq.Header.Set("Content-Type", "application/json")
	smsW := httptest.NewRecorder()
	r.ServeHTTP(smsW, smsReq)
	if smsW.Code != http.StatusCreated {
		t.Fatalf("expected 201 queued SMS, got %d: %s", smsW.Code, smsW.Body.String())
	}

	// Wait until the dispatch job has run and snoozed (no device yet). Otherwise it
	// can run after registration below and claim the message before the pull does.
	waitForSnooze(t, app.Queue(), smsApp.QueueDispatch)

	// Register device
	regPayload, _ := json.Marshal(map[string]any{
		"id":         "dev_nat_1",
		"ip_address": "10.0.2.15",
		"port":       8080,
	})
	regReq := httptest.NewRequest(http.MethodPost, "/v1/devices/register", bytes.NewReader(regPayload))
	regReq.Header.Set("X-API-Key", "test_api_key_123")
	regReq.Header.Set("Content-Type", "application/json")
	regW := httptest.NewRecorder()
	r.ServeHTTP(regW, regReq)
	if regW.Code != http.StatusCreated {
		t.Fatalf("expected 201 register, got %d", regW.Code)
	}

	// Pull queued messages once -> claims 1
	pullReq := httptest.NewRequest(http.MethodPost, "/v1/devices/dev_nat_1/pull?limit=5", nil)
	pullReq.Header.Set("X-API-Key", "test_api_key_123")
	pullW := httptest.NewRecorder()
	r.ServeHTTP(pullW, pullReq)
	if pullW.Code != http.StatusOK {
		t.Fatalf("expected 200 pull, got %d: %s", pullW.Code, pullW.Body.String())
	}

	var pullRes struct {
		Data struct {
			Count int `json:"count"`
		} `json:"data"`
	}
	if err := json.Unmarshal(pullW.Body.Bytes(), &pullRes); err != nil {
		t.Fatalf("decode pull response: %v", err)
	}
	if pullRes.Data.Count != 1 {
		t.Fatalf("expected 1 claimed message, got %d", pullRes.Data.Count)
	}

	// Second pull -> 0 (idempotent claiming)
	pullReq2 := httptest.NewRequest(http.MethodPost, "/v1/devices/dev_nat_1/pull?limit=5", nil)
	pullReq2.Header.Set("X-API-Key", "test_api_key_123")
	pullW2 := httptest.NewRecorder()
	r.ServeHTTP(pullW2, pullReq2)
	if err := json.Unmarshal(pullW2.Body.Bytes(), &pullRes); err != nil {
		t.Fatalf("decode second pull response: %v", err)
	}
	if pullRes.Data.Count != 0 {
		t.Fatalf("expected 0 claimed messages on second pull, got %d", pullRes.Data.Count)
	}

	// Mark device offline
	offPayload, _ := json.Marshal(map[string]any{"device_id": "dev_nat_1"})
	offReq := httptest.NewRequest(http.MethodPost, "/v1/devices/offline", bytes.NewReader(offPayload))
	offReq.Header.Set("X-API-Key", "test_api_key_123")
	offReq.Header.Set("Content-Type", "application/json")
	offW := httptest.NewRecorder()
	r.ServeHTTP(offW, offReq)
	if offW.Code != http.StatusOK {
		t.Fatalf("expected 200 offline, got %d", offW.Code)
	}
}

func TestOutboundSyncAndDeliveryRateBounds(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	// Sync mobile-originated outbound SMS
	outboundPayload, _ := json.Marshal(map[string]any{
		"id":         "sms_mobile_001",
		"to":         "+15553334444",
		"message":    "Sent from phone UI",
		"sim":        1,
		"sim_used":   "SIM 1 - MTN",
		"device_id":  "android_gw_1",
		"status":     "SENDING",
		"latency_ms": 120,
	})
	outReq := httptest.NewRequest(http.MethodPost, "/v1/webhooks/mobile/outbound", bytes.NewReader(outboundPayload))
	outReq.Header.Set("X-API-Key", "test_api_key_123")
	outReq.Header.Set("Content-Type", "application/json")
	outW := httptest.NewRecorder()
	r.ServeHTTP(outW, outReq)
	if outW.Code != http.StatusCreated {
		t.Fatalf("expected 201 outbound sync, got %d: %s", outW.Code, outW.Body.String())
	}

	// Report DELIVERED via status webhook
	statusPayload, _ := json.Marshal(map[string]any{
		"event":     "sms.status_update",
		"id":        "sms_mobile_001",
		"recipient": "+15553334444",
		"status":    "DELIVERED",
		"timestamp": time.Now().UnixMilli(),
	})
	stReq := httptest.NewRequest(http.MethodPost, "/v1/webhooks/mobile/status", bytes.NewReader(statusPayload))
	stReq.Header.Set("X-API-Key", "test_api_key_123")
	stReq.Header.Set("Content-Type", "application/json")
	stW := httptest.NewRecorder()
	r.ServeHTTP(stW, stReq)
	if stW.Code != http.StatusOK {
		t.Fatalf("expected 200 status update, got %d: %s", stW.Code, stW.Body.String())
	}

	// Verify metrics delivery_rate <= 100.0
	mReq := httptest.NewRequest(http.MethodGet, "/v1/metrics", nil)
	mReq.Header.Set("X-API-Key", "test_api_key_123")
	mW := httptest.NewRecorder()
	r.ServeHTTP(mW, mReq)
	if mW.Code != http.StatusOK {
		t.Fatalf("expected 200 metrics, got %d", mW.Code)
	}

	var mRes struct {
		Data struct {
			Sms struct {
				DeliveryRate float64 `json:"delivery_rate"`
			} `json:"sms"`
		} `json:"data"`
	}
	if err := json.Unmarshal(mW.Body.Bytes(), &mRes); err != nil {
		t.Fatalf("decode metrics: %v", err)
	}
	if mRes.Data.Sms.DeliveryRate > 100.0 {
		t.Fatalf("delivery_rate must never exceed 100.0, got %v", mRes.Data.Sms.DeliveryRate)
	}
}

func TestRejectsUnsafeCallbackURL(t *testing.T) {
	r, _, _, _ := setupTestServer(t)

	body, _ := json.Marshal(map[string]any{"to": "+15551234567", "message": "hi", "callback_url": "file:///etc/passwd"})
	req := httptest.NewRequest(http.MethodPost, "/v1/sms", bytes.NewReader(body))
	req.Header.Set("X-API-Key", "test_api_key_123")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for unsafe callback_url, got %d: %s", w.Code, w.Body.String())
	}
}

func TestEmptyConfiguredKeyFailsClosed(t *testing.T) {
	h := httputils.APIKeyAuth("")(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {}))
	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/v1/devices", nil))
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 when no key is configured, got %d", w.Code)
	}
}

func TestConfigValidateRejectsWeakKeys(t *testing.T) {
	for _, key := range []string{"", "gw_sec_live_992147", "short"} {
		if err := (config.Config{APIKey: key}).Validate(); err == nil {
			t.Errorf("expected Validate to reject API key %q", key)
		}
	}
	if err := (config.Config{APIKey: "a-long-random-test-key-123"}).Validate(); err != nil {
		t.Errorf("unexpected error: %v", err)
	}
}

// waitForSnooze blocks until queue name has snoozed at least one job. A snoozed
// job is not redelivered for its snooze window, so the caller has that long to act.
func waitForSnooze(t *testing.T, q *queue.Manager, name string) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		stats, err := q.Stats(t.Context())
		if err != nil {
			t.Fatalf("queue stats: %v", err)
		}
		for _, st := range stats {
			if st.Name == name && st.Snoozed > 0 {
				return
			}
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("queue %s never snoozed a job", name)
}
