package httputils

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"
)

// WriteJSON writes a payload as JSON with the specified status code.
func WriteJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if payload == nil {
		return
	}
	_ = json.NewEncoder(w).Encode(payload)
}

// ReadJSON decodes JSON request body into the destination target with a 1MB size bound.
func ReadJSON(r *http.Request, dst any) error {
	if r.Body == nil {
		return errors.New("empty request body")
	}
	defer r.Body.Close()
	limited := io.LimitReader(r.Body, 1<<20) // 1 MB max payload
	decoder := json.NewDecoder(limited)
	if err := decoder.Decode(dst); err != nil {
		return err
	}
	// Check if there are additional tokens
	if err := decoder.Decode(&struct{}{}); err != io.EOF && err != nil {
		return errors.New("request body must only contain a single JSON object")
	}
	return nil
}
