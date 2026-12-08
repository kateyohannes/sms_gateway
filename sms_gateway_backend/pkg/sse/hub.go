package sse

import (
	"encoding/json"
	"fmt"
	"net/http"
	"sync"
	"time"

	"github.com/google/uuid"
)

// TimeFormat is RFC 3339 with millisecond precision, used for event timestamps.
const TimeFormat = "2006-01-02T15:04:05.000Z07:00"

type Event struct {
	ID        string `json:"id"`
	Type      string `json:"type"`
	Topic     string `json:"topic"`
	Data      any    `json:"data"`
	Timestamp string `json:"timestamp"`
}

type Client struct {
	ID        string
	Topic     string
	channel   chan Event
	createdAt time.Time
}

type Hub struct {
	mu         sync.RWMutex
	clients    map[string]*Client
	activities []Event
	maxHistory int
}

func NewHub(maxHistory int) *Hub {
	if maxHistory <= 0 {
		maxHistory = 100
	}
	return &Hub{
		clients:    make(map[string]*Client),
		activities: make([]Event, 0, maxHistory),
		maxHistory: maxHistory,
	}
}

func (h *Hub) Register(topic string) *Client {
	h.mu.Lock()
	defer h.mu.Unlock()

	client := &Client{
		ID:        uuid.NewString(),
		Topic:     topic,
		channel:   make(chan Event, 64),
		createdAt: time.Now().UTC(),
	}
	h.clients[client.ID] = client
	return client
}

func (h *Hub) Unregister(client *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	if _, exists := h.clients[client.ID]; exists {
		delete(h.clients, client.ID)
		close(client.channel)
	}
}

func (h *Hub) Broadcast(eventType, topic string, data any) {
	h.Deliver(Event{
		ID:        uuid.NewString(),
		Type:      eventType,
		Topic:     topic,
		Data:      data,
		Timestamp: time.Now().UTC().Format(TimeFormat),
	})
}

// Deliver records a fully-formed event (id and timestamp already set, e.g. by
// the NATS event bus) and fans it out to connected stream clients.
func (h *Hub) Deliver(ev Event) {
	h.mu.Lock()
	defer h.mu.Unlock()

	// Buffer into recent activities
	h.activities = append([]Event{ev}, h.activities...)
	if len(h.activities) > h.maxHistory {
		h.activities = h.activities[:h.maxHistory]
	}

	// Broadcast to clients
	for _, client := range h.clients {
		if client.Topic == "" || client.Topic == "all" || client.Topic == ev.Topic {
			select {
			case client.channel <- ev:
			default:
				// Skip if channel buffer is full
			}
		}
	}
}

func (h *Hub) GetRecentActivities(limit int) []Event {
	h.mu.RLock()
	defer h.mu.RUnlock()

	if limit <= 0 || limit > len(h.activities) {
		limit = len(h.activities)
	}

	result := make([]Event, limit)
	copy(result, h.activities[:limit])
	return result
}

func (h *Hub) ActiveClientsCount() int {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.clients)
}

// ServeHTTP handles the SSE stream connection
func (h *Hub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "Streaming unsupported", http.StatusInternalServerError)
		return
	}

	topic := r.URL.Query().Get("topic")
	client := h.Register(topic)
	defer h.Unregister(client)

	// Clear server write deadline for long-lived SSE connections
	_ = http.NewResponseController(w).SetWriteDeadline(time.Time{})

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")
	w.Header().Set("X-Accel-Buffering", "no")
	w.Header().Set("Access-Control-Allow-Origin", "*")

	// Send initial connection event
	initData, _ := json.Marshal(map[string]any{
		"client_id": client.ID,
		"topic":     topic,
		"message":   "Connected to SMS Gateway Realtime Event Stream",
		"timestamp": time.Now().UTC().Format(time.RFC3339),
	})
	fmt.Fprintf(w, "event: connected\ndata: %s\n\n", string(initData))
	flusher.Flush()

	ticker := time.NewTicker(15 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-r.Context().Done():
			return
		case <-ticker.C:
			// Keepalive comment ping
			fmt.Fprintf(w, ": keepalive %s\n\n", time.Now().UTC().Format(time.RFC3339))
			flusher.Flush()
		case ev, open := <-client.channel:
			if !open {
				return
			}
			dataBytes, err := json.Marshal(ev.Data)
			if err != nil {
				continue
			}
			// "ts" is an extension field carrying when the event happened; standard
			// SSE clients ignore unknown fields, so existing consumers are unaffected.
			fmt.Fprintf(w, "id: %s\nevent: %s\nts: %s\ndata: %s\n\n", ev.ID, ev.Type, ev.Timestamp, string(dataBytes))
			flusher.Flush()
		}
	}
}
