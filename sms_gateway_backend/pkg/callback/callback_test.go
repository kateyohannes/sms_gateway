package callback

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestValidateURL(t *testing.T) {
	cases := []struct {
		url     string
		allowed []string
		ok      bool
	}{
		{"https://example.com/hook", nil, true},
		{"ftp://example.com", nil, false},
		{"https://user:pw@example.com", nil, false},
		{"not a url", nil, false},
		{"https://example.com/x", []string{"example.com"}, true},
		{"https://evil.com/x", []string{"example.com"}, false},
	}
	for _, c := range cases {
		if err := ValidateURL(c.url, c.allowed); (err == nil) != c.ok {
			t.Errorf("ValidateURL(%q, %v) err=%v, want ok=%v", c.url, c.allowed, err, c.ok)
		}
	}
}

func TestSenderBlocksLoopback(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {}))
	defer srv.Close()

	err := NewSender("k", time.Second, false).Send(context.Background(), srv.URL, []byte(`{}`))
	if !errors.Is(err, ErrBlockedAddress) {
		t.Fatalf("expected ErrBlockedAddress, got %v", err)
	}
}

func TestSenderSignsAndRetries(t *testing.T) {
	var calls atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if calls.Add(1) == 1 {
			w.WriteHeader(http.StatusBadGateway)
			return
		}
		body, _ := io.ReadAll(r.Body)
		ts, _ := strconv.ParseInt(r.Header.Get("X-Gateway-Timestamp"), 10, 64)
		if r.Header.Get("X-Gateway-Signature") != "sha256="+Sign("secret", ts, body) {
			t.Error("bad signature")
		}
		if strings.Contains(r.Header.Get("Authorization")+r.Header.Get("X-API-Key"), "secret") {
			t.Error("secret leaked in headers")
		}
	}))
	defer srv.Close()

	s := NewSender("secret", time.Second, true)
	s.backoff = time.Millisecond
	if err := s.Send(context.Background(), srv.URL, []byte(`{"a":1}`)); err != nil {
		t.Fatal(err)
	}
	if calls.Load() != 2 {
		t.Fatalf("expected 2 calls, got %d", calls.Load())
	}
}

// Same vector as the Flutter test (test/services/gateway_security_test.dart) so both sides stay compatible.
func TestSignVector(t *testing.T) {
	if got := Sign("secret", 1700000000, []byte(`{"a":1}`)); got != "49f24e537407743fa4a0242bb63b94b9a47ee99cbbe071ccd8a22550ae411686" {
		t.Fatalf("unexpected signature %s", got)
	}
}

func TestSenderDoesNotRetryClientErrors(t *testing.T) {
	var hits atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		hits.Add(1)
		w.WriteHeader(http.StatusUnauthorized)
	}))
	defer srv.Close()
	s := NewSender("secret", time.Second, true)
	err := s.Send(context.Background(), srv.URL, []byte(`{}`))
	if !errors.Is(err, ErrRejected) {
		t.Fatalf("err = %v, want ErrRejected", err)
	}
	if hits.Load() != 1 {
		t.Fatalf("4xx was retried %d times", hits.Load())
	}
}
