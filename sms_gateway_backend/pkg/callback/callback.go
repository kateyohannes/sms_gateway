// Package callback delivers signed webhooks to caller-supplied URLs without
// letting those URLs reach the gateway's own network (SSRF).
package callback

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"syscall"
	"time"
)

var ErrBlockedAddress = errors.New("callback target resolves to a private or loopback address")

// ErrRejected means the receiver answered with a 4xx client error: resending the
// same request will not help, so it is not retried.
var ErrRejected = errors.New("callback rejected by receiver")

// ValidateURL checks a caller-supplied callback URL before it is stored.
func ValidateURL(raw string, allowedHosts []string) error {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil {
		return fmt.Errorf("invalid callback_url: %w", err)
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return errors.New("callback_url must use http or https")
	}
	if u.Hostname() == "" || u.User != nil {
		return errors.New("callback_url must have a host and no credentials")
	}
	if len(allowedHosts) == 0 {
		return nil
	}
	host := strings.ToLower(u.Hostname())
	for _, h := range allowedHosts {
		if strings.ToLower(strings.TrimSpace(h)) == host {
			return nil
		}
	}
	return fmt.Errorf("callback_url host %q is not in CALLBACK_ALLOWED_HOSTS", host)
}

// Sign returns the hex HMAC-SHA256 of "<timestamp>.<body>".
func Sign(secret string, timestamp int64, body []byte) string {
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(strconv.FormatInt(timestamp, 10) + "."))
	mac.Write(body)
	return hex.EncodeToString(mac.Sum(nil))
}

// Sender posts signed JSON callbacks with retries.
type Sender struct {
	client   *http.Client
	secret   string
	attempts int
	backoff  time.Duration
}

// NewSender builds a sender. Unless allowPrivate is set, connections to
// loopback, private, link-local and unspecified IPs are refused at dial time,
// which also covers DNS rebinding and redirects.
func NewSender(secret string, timeout time.Duration, allowPrivate bool) *Sender {
	dialer := &net.Dialer{Timeout: timeout}
	if !allowPrivate {
		dialer.Control = func(_, address string, _ syscall.RawConn) error {
			host, _, err := net.SplitHostPort(address)
			if err != nil {
				return err
			}
			ip := net.ParseIP(host)
			if ip == nil || ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast() ||
				ip.IsLinkLocalMulticast() || ip.IsUnspecified() || ip.IsMulticast() {
				return ErrBlockedAddress
			}
			return nil
		}
	}
	return &Sender{
		client: &http.Client{
			Timeout:   timeout,
			Transport: &http.Transport{DialContext: dialer.DialContext, Proxy: nil},
			CheckRedirect: func(*http.Request, []*http.Request) error {
				return http.ErrUseLastResponse
			},
		},
		secret:   secret,
		attempts: 3,
		backoff:  time.Second,
	}
}

// Send posts body to target, retrying on network errors, 5xx, 408 and 429.
// Other 4xx responses return ErrRejected immediately.
func (s *Sender) Send(ctx context.Context, target string, body []byte) error {
	var lastErr error
	for i := 0; i < s.attempts; i++ {
		if i > 0 {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(s.backoff * time.Duration(1<<(i-1))):
			}
		}
		lastErr = s.post(ctx, target, body)
		if lastErr == nil || errors.Is(lastErr, ErrBlockedAddress) || errors.Is(lastErr, ErrRejected) {
			return lastErr
		}
	}
	return lastErr
}

func (s *Sender) post(ctx context.Context, target string, body []byte) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, target, bytes.NewReader(body))
	if err != nil {
		return err
	}
	ts := time.Now().Unix()
	req.Header.Set("Content-Type", "application/json; charset=utf-8")
	req.Header.Set("X-Gateway-Timestamp", strconv.FormatInt(ts, 10))
	req.Header.Set("X-Gateway-Signature", "sha256="+Sign(s.secret, ts, body))

	resp, err := s.client.Do(req)
	if err != nil {
		return err
	}
	_ = resp.Body.Close()
	switch {
	case resp.StatusCode >= 500, resp.StatusCode == http.StatusRequestTimeout, resp.StatusCode == http.StatusTooManyRequests:
		return fmt.Errorf("callback returned HTTP %d", resp.StatusCode)
	case resp.StatusCode >= 400:
		return fmt.Errorf("%w: HTTP %d", ErrRejected, resp.StatusCode)
	}
	return nil
}
