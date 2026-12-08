package httputils

import (
	"context"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// Two kinds of callers use the API:
//
//	admin  — the dashboard and integrations, with the shared API key
//	device — an enrolled phone, with its own device token (gwd_…)
//
// Device endpoints accept only device tokens, so a leaked shared key cannot be
// used to impersonate a phone, and each phone can be revoked on its own.

type deviceCtxKey struct{}

// DeviceAuthenticator resolves a device token to the device's id.
type DeviceAuthenticator func(ctx context.Context, token string) (deviceID string, err error)

// DeviceID returns the authenticated device for this request, if any.
func DeviceID(ctx context.Context) (string, bool) {
	id, ok := ctx.Value(deviceCtxKey{}).(string)
	return id, ok && id != ""
}

func withDevice(r *http.Request, id string) *http.Request {
	return r.WithContext(context.WithValue(r.Context(), deviceCtxKey{}, id))
}

func unauthorized(w http.ResponseWriter, msg string) {
	WriteJSON(w, http.StatusUnauthorized, map[string]any{
		"success":          false,
		"error":            "UNAUTHORIZED",
		"error_message":    msg,
		"message":          msg,
		"response_message": "Authentication required",
		"response_code":    "UNAUTHORIZED",
		"timestamp":        time.Now().UTC().Format(time.RFC3339),
	})
}

// bearer extracts a token from "Authorization: Bearer …" or X-Device-Token.
func bearer(r *http.Request) string {
	if t := strings.TrimSpace(r.Header.Get("X-Device-Token")); t != "" {
		return t
	}
	if a := r.Header.Get("Authorization"); strings.HasPrefix(a, "Bearer ") {
		return strings.TrimSpace(strings.TrimPrefix(a, "Bearer "))
	}
	return ""
}

// DeviceAuth requires a valid device token.
func DeviceAuth(auth DeviceAuthenticator) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			tok := bearer(r)
			if tok == "" {
				unauthorized(w, "Device token required: enroll this device and send Authorization: Bearer <device_token>")
				return
			}
			id, err := auth(r.Context(), tok)
			if err != nil {
				unauthorized(w, "Invalid or revoked device token")
				return
			}
			next.ServeHTTP(w, withDevice(r, id))
		})
	}
}

// AdminOrDeviceAuth accepts the shared API key (admin) or a device token.
func AdminOrDeviceAuth(apiKey string, auth DeviceAuthenticator) func(http.Handler) http.Handler {
	key := strings.TrimSpace(apiKey)
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if k := strings.TrimSpace(extractAPIKey(r)); key != "" && secureEquals(k, key) {
				next.ServeHTTP(w, r)
				return
			}
			if tok := bearer(r); tok != "" {
				if id, err := auth(r.Context(), tok); err == nil {
					next.ServeHTTP(w, withDevice(r, id))
					return
				}
			}
			unauthorized(w, "Invalid or missing API key or device token")
		})
	}
}

// FailureLimiter blocks a client IP after too many failed attempts in a window
// (used to make guessing enrollment codes impractical).
type FailureLimiter struct {
	mu     sync.Mutex
	max    int
	window time.Duration
	hits   map[string][]time.Time
}

func NewFailureLimiter(max int, window time.Duration) *FailureLimiter {
	return &FailureLimiter{max: max, window: window, hits: map[string][]time.Time{}}
}

func clientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func (l *FailureLimiter) prune(ip string, now time.Time) []time.Time {
	kept := l.hits[ip][:0]
	for _, t := range l.hits[ip] {
		if now.Sub(t) < l.window {
			kept = append(kept, t)
		}
	}
	if len(kept) == 0 {
		delete(l.hits, ip)
	} else {
		l.hits[ip] = kept
	}
	return kept
}

// Blocked reports whether this client has used up its failures.
func (l *FailureLimiter) Blocked(r *http.Request) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	return len(l.prune(clientIP(r), time.Now())) >= l.max
}

// Fail records a failed attempt.
func (l *FailureLimiter) Fail(r *http.Request) {
	l.mu.Lock()
	defer l.mu.Unlock()
	ip := clientIP(r)
	l.hits[ip] = append(l.prune(ip, time.Now()), time.Now())
}

// LANBaseURLs lists http://<ip>:<port> for this host's non-loopback IPv4
// addresses (port taken from the request), so the dashboard can tell an admin
// which URL a phone on the same network should use.
func LANBaseURLs(r *http.Request) []string {
	port := "8090"
	if _, p, err := net.SplitHostPort(r.Host); err == nil && p != "" {
		port = p
	}
	out := []string{}
	ifaces, err := net.Interfaces()
	if err != nil {
		return out
	}
	for _, ifc := range ifaces {
		if ifc.Flags&net.FlagUp == 0 || ifc.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, _ := ifc.Addrs()
		for _, a := range addrs {
			ipn, ok := a.(*net.IPNet)
			if !ok || ipn.IP.To4() == nil || ipn.IP.IsLinkLocalUnicast() {
				continue
			}
			out = append(out, "http://"+net.JoinHostPort(ipn.IP.String(), port))
		}
	}
	return out
}
