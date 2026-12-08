package domain

import (
	"context"
	"errors"
	"time"
)

var ErrSmsNotFound = errors.New("sms message not found")

// ErrNotRetryable is returned when retrying a message that already reached the carrier.
var ErrNotRetryable = errors.New("only FAILED or QUEUED messages can be retried")

type Metrics struct {
	TotalProcessed int64   `json:"total_processed"`
	TotalSent      int64   `json:"total_sent"`
	TotalDelivered int64   `json:"total_delivered"`
	TotalFailed    int64   `json:"total_failed"`
	TotalQueued    int64   `json:"total_queued"`
	DeliveryRate   float64 `json:"delivery_rate"`
	AvgLatencyMs   float64 `json:"avg_latency_ms"`
}

type Repository interface {
	Create(ctx context.Context, msg *SmsMessage) error
	Update(ctx context.Context, msg *SmsMessage) error
	GetByID(ctx context.Context, id string) (*SmsMessage, error)
	List(ctx context.Context, filter ListFilter, page, perPage int) ([]*SmsMessage, int64, error)
	ClaimQueuedForDevice(ctx context.Context, deviceID string, limit int) ([]*SmsMessage, error)
	GetMetrics(ctx context.Context) (*Metrics, error)
	// All returns every message, newest first.
	All(ctx context.Context) ([]*SmsMessage, error)
	// CreatedBetween returns messages with from <= created_at < to, newest first.
	CreatedBetween(ctx context.Context, from, to time.Time) ([]*SmsMessage, error)
	// ByRecipientKey returns every message to one subscriber (see phone.Key), oldest first.
	ByRecipientKey(ctx context.Context, key string) ([]*SmsMessage, error)
	// ClaimForDispatch atomically moves one QUEUED message to SENDING.
	// Returns ErrNotQueued when another worker or a device pull got it first.
	ClaimForDispatch(ctx context.Context, id string) (*SmsMessage, error)
	// QueuedStale lists QUEUED messages not updated since before, oldest first (reconciler).
	QueuedStale(ctx context.Context, before time.Time, limit int) ([]*SmsMessage, error)
	// Version changes on every write; used to key caches of derived data.
	Version() uint64
}

// ErrNotQueued means a message was no longer QUEUED when a worker tried to claim it.
var ErrNotQueued = errors.New("message is not queued")
