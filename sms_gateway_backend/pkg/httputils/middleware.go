package httputils

import (
	"context"
	"crypto/subtle"
	"encoding/base64"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
)

type contextKey string

const (
	RequestIDKey contextKey = "request_id"
)

// RequestID attaches a unique X-Request-ID to every request.
func RequestID(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		reqID := r.Header.Get("X-Request-ID")
		if reqID == "" {
			reqID = uuid.NewString()
		}
		w.Header().Set("X-Request-ID", reqID)
		ctx := context.WithValue(r.Context(), RequestIDKey, reqID)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

// CORS adds standard CORS headers.
func CORS(allowedOrigins []string) func(http.Handler) http.Handler {
	originsMap := make(map[string]bool)
	allowAll := false
	for _, o := range allowedOrigins {
		if o == "*" {
			allowAll = true
			break
		}
		originsMap[strings.TrimSpace(o)] = true
	}

	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			origin := r.Header.Get("Origin")
			if allowAll {
				w.Header().Set("Access-Control-Allow-Origin", "*")
			} else if origin != "" && originsMap[origin] {
				w.Header().Set("Access-Control-Allow-Origin", origin)
				w.Header().Set("Vary", "Origin")
			}

			w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS, PATCH")
			w.Header().Set("Access-Control-Allow-Headers", "Accept, Authorization, Content-Type, X-API-Key, X-Request-ID, X-Device-ID")
			w.Header().Set("Access-Control-Max-Age", "86400")

			if r.Method == http.MethodOptions {
				w.WriteHeader(http.StatusOK)
				return
			}

			next.ServeHTTP(w, r)
		})
	}
}

// APIKeyAuth validates X-API-Key, Authorization Bearer, or Authorization Basic header.
func APIKeyAuth(requiredKey string) func(http.Handler) http.Handler {
	trimmedRequired := strings.TrimSpace(requiredKey)
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			key := extractAPIKey(r)
			// An empty configured key rejects everything (fail closed); config.Validate stops it at startup.
			if trimmedRequired == "" || !secureEquals(strings.TrimSpace(key), trimmedRequired) {
				WriteJSON(w, http.StatusUnauthorized, map[string]any{
					"success":          false,
					"error":            "UNAUTHORIZED",
					"error_message":    "Invalid or missing API key",
					"message":          "Invalid or missing API key",
					"response_message": "Authentication required",
					"response_code":    "UNAUTHORIZED",
					"timestamp":        time.Now().UTC().Format(time.RFC3339),
				})
				return
			}

			next.ServeHTTP(w, r)
		})
	}
}

func extractAPIKey(r *http.Request) string {
	if key := r.Header.Get("X-API-Key"); key != "" {
		return key
	}
	auth := r.Header.Get("Authorization")
	if strings.HasPrefix(auth, "Bearer ") {
		return strings.TrimPrefix(auth, "Bearer ")
	}
	if strings.HasPrefix(auth, "Basic ") {
		encoded := strings.TrimSpace(strings.TrimPrefix(auth, "Basic "))
		if decoded, err := base64.StdEncoding.DecodeString(encoded); err == nil {
			creds := string(decoded)
			if idx := strings.IndexByte(creds, ':'); idx >= 0 {
				// Accept either <user>:<apiKey> or <apiKey>:<unused>
				pass := creds[idx+1:]
				if pass != "" {
					return pass
				}
				return creds[:idx]
			}
			return creds
		}
	}
	return ""
}

func secureEquals(a, b string) bool {
	if len(a) != len(b) {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(a), []byte(b)) == 1
}
