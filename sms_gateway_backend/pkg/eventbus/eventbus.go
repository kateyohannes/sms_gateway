// Package eventbus carries internal domain events (sms.created, device.offline, …)
// over the embedded NATS server.
//
// Services depend only on the Publisher interface. Subscribers — the SSE bridge
// that feeds the realtime stream, or any future consumer — subscribe on NATS, so
// producers and consumers never import each other.
package eventbus

import (
	"encoding/json"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/nats-io/nats.go"
	"github.com/rs/zerolog"

	"sms_gateway_backend/pkg/sse"
)

// SubjectPrefix namespaces every event subject: gw.events.<type>, e.g. gw.events.sms.created.
const SubjectPrefix = "gw.events."

// Publisher publishes a domain event. It must not block the caller on consumers.
type Publisher interface {
	Publish(eventType, topic string, data any)
}

// Envelope is the wire format of every event.
type Envelope struct {
	ID        string          `json:"id"`
	Type      string          `json:"type"`
	Topic     string          `json:"topic"`
	Timestamp string          `json:"timestamp"`
	Data      json.RawMessage `json:"data"`
}

// NATS publishes events on core NATS (fire-and-forget, in order per connection).
type NATS struct {
	nc  *nats.Conn
	log zerolog.Logger
}

func NewNATS(nc *nats.Conn, log zerolog.Logger) *NATS {
	return &NATS{nc: nc, log: log.With().Str("component", "eventbus").Logger()}
}

func (b *NATS) Publish(eventType, topic string, data any) {
	raw, err := json.Marshal(data)
	if err != nil {
		b.log.Error().Err(err).Str("type", eventType).Msg("marshal event")
		return
	}
	env, _ := json.Marshal(Envelope{
		ID:        uuid.NewString(),
		Type:      eventType,
		Topic:     topic,
		Timestamp: time.Now().UTC().Format(sse.TimeFormat),
		Data:      raw,
	})
	if err := b.nc.Publish(SubjectPrefix+sanitize(eventType), env); err != nil {
		b.log.Error().Err(err).Str("type", eventType).Msg("publish event")
	}
}

// Subscribe calls fn for every event whose type matches pattern
// (NATS wildcards: "sms.*", "device.>", ">" for all).
func Subscribe(nc *nats.Conn, pattern string, fn func(Envelope)) (*nats.Subscription, error) {
	return nc.Subscribe(SubjectPrefix+pattern, func(m *nats.Msg) {
		var env Envelope
		if json.Unmarshal(m.Data, &env) == nil {
			fn(env)
		}
	})
}

// BridgeToSSE forwards every event to the SSE hub, preserving id and timestamp,
// so /v1/events/stream and /v1/activities see exactly what was published.
func BridgeToSSE(nc *nats.Conn, hub *sse.Hub) (*nats.Subscription, error) {
	return Subscribe(nc, ">", func(env Envelope) {
		hub.Deliver(sse.Event{ID: env.ID, Type: env.Type, Topic: env.Topic, Timestamp: env.Timestamp, Data: env.Data})
	})
}

// Direct publishes straight into the SSE hub without NATS (used by unit tests).
type Direct struct{ Hub *sse.Hub }

func (d Direct) Publish(eventType, topic string, data any) {
	if d.Hub != nil {
		d.Hub.Broadcast(eventType, topic, data)
	}
}

// Nop discards events.
type Nop struct{}

func (Nop) Publish(string, string, any) {}

// sanitize keeps the event type a valid NATS subject (no spaces or wildcards).
func sanitize(t string) string {
	t = strings.TrimSpace(t)
	if t == "" {
		return "unknown"
	}
	return strings.NewReplacer(" ", "_", "*", "_", ">", "_").Replace(t)
}
