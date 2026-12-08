package domain

import "time"

type SmsStatus string

const (
	SmsStatusQueued    SmsStatus = "QUEUED"
	SmsStatusSending   SmsStatus = "SENDING"
	SmsStatusSent      SmsStatus = "SENT"
	SmsStatusDelivered SmsStatus = "DELIVERED"
	SmsStatusFailed    SmsStatus = "FAILED"
)

type SmsMessage struct {
	ID           string     `json:"id"`
	Recipient    string     `json:"recipient"`
	Body         string     `json:"body"`
	SimSlot      int        `json:"sim_slot"`
	Priority     string     `json:"priority"`
	DeviceID     string     `json:"device_id,omitempty"`
	SimUsed      string     `json:"sim_used,omitempty"`
	Status       SmsStatus  `json:"status"`
	ErrorCode    string     `json:"error_code,omitempty"`
	ErrorMessage string     `json:"error_message,omitempty"`
	LatencyMs    int64      `json:"latency_ms"`
	RetryCount   int        `json:"retry_count,omitempty"`
	CallbackURL  string     `json:"callback_url,omitempty"`
	CreatedAt    time.Time  `json:"created_at"`
	UpdatedAt    time.Time  `json:"updated_at"`
	DeliveredAt  *time.Time `json:"delivered_at,omitempty"`
	// NextAttemptAt is the earliest time the dispatch worker may try again (internal).
	NextAttemptAt time.Time `json:"-"`
}

type ListFilter struct {
	Status    string
	Recipient string
	DeviceID  string
}
