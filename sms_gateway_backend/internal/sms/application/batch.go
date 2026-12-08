package application

import (
	"context"
	"errors"
	"strings"
	"time"

	"sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/pkg/callback"
)

// MaxBatchSize caps one POST /v1/sms/batch request.
const MaxBatchSize = 1000

type SendBatchInput struct {
	Messages []SendSmsInput `json:"messages"`
	// Defaults apply to any message that leaves the field empty.
	Defaults SendSmsInput `json:"defaults"`
}

type BatchItemResult struct {
	Index  int    `json:"index"`
	ID     string `json:"id,omitempty"`
	To     string `json:"to"`
	Status string `json:"status"`
	Error  string `json:"error,omitempty"`
}

type BatchResult struct {
	Accepted int               `json:"accepted"`
	Rejected int               `json:"rejected"`
	Results  []BatchItemResult `json:"results"`
}

// SendBatch validates every message, stores the valid ones as QUEUED and enqueues
// a dispatch job for each. Dispatch happens on the sms_dispatch workers (or a
// device pull), so a large batch never blocks the request on phone round-trips.
func (s *SmsService) SendBatch(ctx context.Context, in SendBatchInput) (*BatchResult, error) {
	if len(in.Messages) == 0 {
		return nil, errors.New("messages must contain at least one item")
	}
	if len(in.Messages) > MaxBatchSize {
		return nil, errors.New("too many messages in one batch (max 1000)")
	}

	res := &BatchResult{Results: make([]BatchItemResult, 0, len(in.Messages))}
	for i, m := range in.Messages {
		m = applyDefaults(m, in.Defaults)
		item := BatchItemResult{Index: i, To: strings.TrimSpace(m.To)}
		if err := s.validate(m); err != nil {
			item.Status = "REJECTED"
			item.Error = err.Error()
			res.Rejected++
			res.Results = append(res.Results, item)
			continue
		}

		now := time.Now().UTC()
		msg := &domain.SmsMessage{
			ID:           s.nextID(),
			Recipient:    strings.TrimSpace(m.To),
			Body:         strings.TrimSpace(m.Message),
			SimSlot:      m.SimSlot,
			Priority:     m.Priority,
			DeviceID:     m.DeviceID,
			Status:       domain.SmsStatusQueued,
			ErrorMessage: "Queued by batch; awaiting dispatch",
			CallbackURL:  strings.TrimSpace(m.CallbackURL),
			CreatedAt:    now,
			UpdatedAt:    now,
		}
		if err := s.repo.Create(ctx, msg); err != nil {
			item.Status = "REJECTED"
			item.Error = err.Error()
			res.Rejected++
			res.Results = append(res.Results, item)
			continue
		}
		s.publish("sms.queued", msg)
		s.enqueueDispatch(ctx, msg.ID, 0)
		item.ID = msg.ID
		item.Status = string(msg.Status)
		res.Accepted++
		res.Results = append(res.Results, item)
	}
	return res, nil
}

func applyDefaults(m, d SendSmsInput) SendSmsInput {
	if m.SimSlot <= 0 {
		m.SimSlot = d.SimSlot
	}
	if m.SimSlot <= 0 {
		m.SimSlot = 1
	}
	if m.Priority == "" {
		m.Priority = d.Priority
	}
	if m.Priority == "" {
		m.Priority = "normal"
	}
	if m.DeviceID == "" {
		m.DeviceID = d.DeviceID
	}
	if m.CallbackURL == "" {
		m.CallbackURL = d.CallbackURL
	}
	return m
}

func (s *SmsService) validate(m SendSmsInput) error {
	if strings.TrimSpace(m.To) == "" {
		return errors.New("recipient 'to' is required")
	}
	if strings.TrimSpace(m.Message) == "" {
		return errors.New("message body is required")
	}
	if cb := strings.TrimSpace(m.CallbackURL); cb != "" {
		return callback.ValidateURL(cb, s.callbackHosts)
	}
	return nil
}

// AllMessages returns every stored message, newest first.
func (s *SmsService) AllMessages(ctx context.Context) ([]*domain.SmsMessage, error) {
	return s.repo.All(ctx)
}

// MessagesBetween returns messages created in [from, to), newest first.
func (s *SmsService) MessagesBetween(ctx context.Context, from, to time.Time) ([]*domain.SmsMessage, error) {
	return s.repo.CreatedBetween(ctx, from, to)
}

// MessagesTo returns every message to one subscriber key, oldest first.
func (s *SmsService) MessagesTo(ctx context.Context, key string) ([]*domain.SmsMessage, error) {
	return s.repo.ByRecipientKey(ctx, key)
}

// DataVersion changes whenever a message is written (cache key component).
func (s *SmsService) DataVersion() uint64 { return s.repo.Version() }
