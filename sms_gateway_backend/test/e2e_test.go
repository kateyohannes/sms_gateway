package test

import (
	"bytes"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"sms_gateway_backend/pkg/callback"
)

// TestEndToEndSendDeliverCallback drives the whole outbound flow with a fake phone:
// register device -> POST /v1/sms -> phone receives dispatch -> phone reports DELIVERED
// -> caller's callback_url receives a signed event that does not carry the API key.
func TestEndToEndSendDeliverCallback(t *testing.T) {
	r, smsService, _, _ := setupTestServer(t)
	api := httptest.NewServer(r)
	defer api.Close()

	const key = "test_api_key_123"
	post := func(path string, body any) *http.Response {
		b, _ := json.Marshal(body)
		req, _ := http.NewRequest(http.MethodPost, api.URL+path, bytes.NewReader(b))
		req.Header.Set("X-API-Key", key)
		req.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatalf("POST %s: %v", path, err)
		}
		return resp
	}

	// Fake phone: accepts the dispatch only with its own gateway secret (from enrollment),
	// never with the shared key.
	dispatched := make(chan map[string]any, 1)
	var gatewaySecret atomic.Value
	gatewaySecret.Store("")
	phone := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if got := req.Header.Get("Authorization"); got == "" || got != "Bearer "+gatewaySecret.Load().(string) || got == "Bearer "+key {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		var in map[string]any
		_ = json.NewDecoder(req.Body).Decode(&in)
		dispatched <- in
		_ = json.NewEncoder(w).Encode(map[string]any{"success": true, "messageId": in["message_id"], "status": "SENT", "simUsed": "SIM 1"})
	}))
	defer phone.Close()

	// Caller's webhook receiver.
	type hook struct {
		body []byte
		hdr  http.Header
	}
	hooks := make(chan hook, 1)
	receiver := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		b, _ := io.ReadAll(req.Body)
		hooks <- hook{b, req.Header.Clone()}
	}))
	defer receiver.Close()

	host, portStr, _ := net.SplitHostPort(phone.Listener.Addr().String())
	port, _ := strconv.Atoi(portStr)
	devToken, secret := enrollDevice(t, r, "dev_e2e", host, port)
	gatewaySecret.Store(secret)

	resp := post("/v1/sms", map[string]any{"to": "+15550001111", "message": "e2e hello", "callback_url": receiver.URL + "/hook"})
	if resp.StatusCode != http.StatusCreated {
		b, _ := io.ReadAll(resp.Body)
		t.Fatalf("send: HTTP %d %s", resp.StatusCode, b)
	}

	var got map[string]any
	select {
	case got = <-dispatched:
	case <-time.After(5 * time.Second):
		t.Fatal("phone never received the dispatch")
	}
	if _, leaked := got["callback_url"]; leaked {
		t.Error("callback_url must stay on the backend, not be sent to the phone")
	}
	id, _ := got["message_id"].(string)
	if id == "" {
		t.Fatalf("dispatch had no message_id: %v", got)
	}

	if code, res := apiCallAs(t, r, devToken, http.MethodPost, "/v1/webhooks/mobile/status", map[string]any{"event": "sms.status_update", "id": id, "recipient": "+15550001111", "status": "DELIVERED"}); code != http.StatusOK {
		t.Fatalf("status webhook: HTTP %d %v", code, res)
	}

	select {
	case h := <-hooks:
		ts, _ := strconv.ParseInt(h.hdr.Get("X-Gateway-Timestamp"), 10, 64)
		if h.hdr.Get("X-Gateway-Signature") != "sha256="+callback.Sign(key, ts, h.body) {
			t.Error("callback signature does not verify")
		}
		if h.hdr.Get("X-API-Key") != "" || h.hdr.Get("Authorization") != "" || h.hdr.Get("X-Webhook-Secret") != "" {
			t.Error("callback leaked credentials in headers")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("caller callback never arrived")
	}

	msg, err := smsService.GetByID(t.Context(), id)
	if err != nil || msg.Status != "DELIVERED" {
		t.Fatalf("message not DELIVERED: %+v %v", msg, err)
	}
}
