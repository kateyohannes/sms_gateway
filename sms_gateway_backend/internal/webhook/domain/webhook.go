package domain

import "time"

type IncomingSmsEvent struct {
	Event          string `json:"event,omitempty"`
	ID             string `json:"id"`
	Sender         string `json:"sender"`
	Body           string `json:"body"`
	Timestamp      int64  `json:"timestamp"`
	SubscriptionID int    `json:"subscriptionId,omitempty"`
	// DeviceID / SimSlot identify which gateway and SIM received the SMS.
	// DeviceID may also arrive as the X-Device-ID header.
	DeviceID   string    `json:"device_id,omitempty"`
	SimSlot    int       `json:"sim_slot,omitempty"`
	ReceivedAt time.Time `json:"received_at,omitempty"`
}

type StatusUpdateEvent struct {
	Event        string `json:"event"`
	ID           string `json:"id"`
	Recipient    string `json:"recipient"`
	Status       string `json:"status"`
	ErrorCode    string `json:"errorCode,omitempty"`
	ErrorMessage string `json:"errorMessage,omitempty"`
	Timestamp    int64  `json:"timestamp"`
}

type PingEvent struct {
	Event     string `json:"event,omitempty"`
	Timestamp string `json:"timestamp,omitempty"`
	Message   string `json:"message,omitempty"`
}
