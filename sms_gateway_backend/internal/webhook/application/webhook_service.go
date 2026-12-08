package application

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/rs/zerolog"

	"sms_gateway_backend/internal/queue"
	smsApp "sms_gateway_backend/internal/sms/application"
	smsDomain "sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/callback"
	"sms_gateway_backend/pkg/eventbus"
)

// QueueCallback delivers status updates to a message's callback_url, with retries.
const QueueCallback = "callback_deliver"

// CallbackJob is the payload of a QueueCallback job.
type CallbackJob struct {
	MessageID string                   `json:"message_id"`
	URL       string                   `json:"url"`
	Event     domain.StatusUpdateEvent `json:"event"`
}

// InboundRepository stores received SMS.
type InboundRepository interface {
	Add(ctx context.Context, in *domain.IncomingSmsEvent) error
	List(ctx context.Context, limit int) ([]*domain.IncomingSmsEvent, error)
	Between(ctx context.Context, from, to time.Time) ([]*domain.IncomingSmsEvent, error)
	BySenderKey(ctx context.Context, key string) ([]*domain.IncomingSmsEvent, error)
	Version() uint64
}

type WebhookService struct {
	inbound    InboundRepository
	smsService *smsApp.SmsService
	callbacks  *callback.Sender
	events     eventbus.Publisher
	jobs       smsApp.Enqueuer
	log        zerolog.Logger
}

func NewWebhookService(
	inbound InboundRepository,
	smsService *smsApp.SmsService,
	callbacks *callback.Sender,
	events eventbus.Publisher,
) *WebhookService {
	return &WebhookService{inbound: inbound, smsService: smsService, callbacks: callbacks, events: events, log: zerolog.Nop()}
}

// SetJobs wires the job queue used for callback delivery.
func (s *WebhookService) SetJobs(j smsApp.Enqueuer) { s.jobs = j }

// SetLogger sets the service logger.
func (s *WebhookService) SetLogger(l zerolog.Logger) {
	s.log = l.With().Str("component", "webhook").Logger()
}

func (s *WebhookService) publish(eventType, topic string, data any) {
	if s.events != nil {
		s.events.Publish(eventType, topic, data)
	}
}

func (s *WebhookService) ProcessStatusUpdate(ctx context.Context, in domain.StatusUpdateEvent) error {
	if in.ID == "" {
		return errors.New("message id is required")
	}

	status := smsApp.NormalizeSmsStatus(in.Status)
	if status == "" {
		status = smsDomain.SmsStatusSent
	}

	err := s.smsService.UpdateStatus(ctx, in.ID, status, in.ErrorCode, in.ErrorMessage)
	if errors.Is(err, smsDomain.ErrSmsNotFound) && in.Recipient != "" {
		_, err = s.smsService.IngestOutbound(ctx, smsApp.IngestOutboundInput{
			ID:           in.ID,
			To:           in.Recipient,
			Message:      "(synced via mobile status callback)",
			SimSlot:      1,
			Status:       string(status),
			ErrorCode:    in.ErrorCode,
			ErrorMessage: in.ErrorMessage,
		})
	}
	if err != nil {
		return err
	}

	// The SMS service already published sms.status_update with the full message;
	// this records the raw report from the phone under its own name.
	s.publish("webhook.status_received", "webhooks", in)

	if msg, err := s.smsService.GetByID(ctx, in.ID); err == nil && msg.CallbackURL != "" {
		s.scheduleCallback(ctx, CallbackJob{MessageID: in.ID, URL: msg.CallbackURL, Event: in})
	}
	return nil
}

func (s *WebhookService) scheduleCallback(ctx context.Context, job CallbackJob) {
	if s.jobs != nil {
		if _, err := s.jobs.Enqueue(ctx, QueueCallback, job, 0); err == nil {
			return
		} else {
			s.log.Error().Err(err).Str("message", job.MessageID).Msg("enqueue callback; sending inline")
		}
	}
	go func() { _ = s.deliver(context.Background(), job) }()
}

// HandleCallbackJob is the QueueCallback worker: a failed delivery is retried by
// the queue with backoff and lands in dead letters after the last attempt.
func (s *WebhookService) HandleCallbackJob(ctx context.Context, job queue.Job) error {
	var p CallbackJob
	if err := job.Decode(&p); err != nil || p.URL == "" {
		return queue.Permanent(fmt.Errorf("bad callback payload: %s", job.Payload))
	}
	return s.deliver(ctx, p)
}

func (s *WebhookService) deliver(ctx context.Context, job CallbackJob) error {
	if s.callbacks == nil {
		return nil
	}
	body, err := json.Marshal(job.Event)
	if err != nil {
		return queue.Permanent(err)
	}
	if err := s.callbacks.Send(ctx, job.URL, body); err != nil {
		s.log.Warn().Err(err).Str("message", job.MessageID).Str("url", job.URL).Msg("callback delivery failed")
		if errors.Is(err, callback.ErrRejected) || errors.Is(err, callback.ErrBlockedAddress) {
			return queue.Permanent(err) // straight to dead letters, visible in /v1/queues/dead
		}
		return err
	}
	s.log.Debug().Str("message", job.MessageID).Msg("callback delivered")
	return nil
}

func (s *WebhookService) SyncOutboundSms(ctx context.Context, in smsApp.IngestOutboundInput) (*smsDomain.SmsMessage, error) {
	return s.smsService.IngestOutbound(ctx, in)
}

func (s *WebhookService) RecordPing(ctx context.Context, in domain.PingEvent) {
	s.publish("webhook.ping", "webhooks", in)
}

func (s *WebhookService) IngestIncomingSms(ctx context.Context, in domain.IncomingSmsEvent) error {
	if in.ID == "" {
		in.ID = fmt.Sprintf("inc_%d", time.Now().UnixMilli())
	}
	in.ReceivedAt = time.Now().UTC()
	if err := s.inbound.Add(ctx, &in); err != nil {
		return err
	}
	s.publish("sms.incoming", "inbound", in)
	return nil
}

// ListInbound returns the newest received SMS (limit <= 0: all retained).
func (s *WebhookService) ListInbound(ctx context.Context, limit int) []*domain.IncomingSmsEvent {
	list, err := s.inbound.List(ctx, limit)
	if err != nil {
		s.log.Error().Err(err).Msg("list inbound")
		return []*domain.IncomingSmsEvent{}
	}
	return list
}

// InboundBetween returns SMS received in [from, to).
func (s *WebhookService) InboundBetween(ctx context.Context, from, to time.Time) ([]*domain.IncomingSmsEvent, error) {
	return s.inbound.Between(ctx, from, to)
}

// InboundFrom returns every SMS received from one subscriber key, oldest first.
func (s *WebhookService) InboundFrom(ctx context.Context, key string) ([]*domain.IncomingSmsEvent, error) {
	return s.inbound.BySenderKey(ctx, key)
}

// DataVersion changes whenever an inbound SMS is stored (cache key component).
func (s *WebhookService) DataVersion() uint64 { return s.inbound.Version() }
