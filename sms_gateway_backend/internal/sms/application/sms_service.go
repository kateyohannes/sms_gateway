package application

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync/atomic"
	"time"

	deviceApp "sms_gateway_backend/internal/device/application"
	deviceDomain "sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/internal/queue"
	"sms_gateway_backend/internal/sms/adapters"
	"sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/pkg/eventbus"

	"github.com/rs/zerolog"
)

type SendSmsInput struct {
	To          string `json:"to"`
	Message     string `json:"message"`
	SimSlot     int    `json:"sim"`
	Priority    string `json:"priority"`
	DeviceID    string `json:"device_id,omitempty"`
	CallbackURL string `json:"callback_url,omitempty"`
}

type IngestOutboundInput struct {
	ID           string `json:"id"`
	To           string `json:"to"`
	Message      string `json:"message"`
	SimSlot      int    `json:"sim"`
	SimUsed      string `json:"sim_used,omitempty"`
	Priority     string `json:"priority,omitempty"`
	DeviceID     string `json:"device_id,omitempty"`
	Status       string `json:"status,omitempty"`
	LatencyMs    int64  `json:"latency_ms,omitempty"`
	ErrorCode    string `json:"error_code,omitempty"`
	ErrorMessage string `json:"error_message,omitempty"`
}

// QueueDispatch is the job queue that delivers QUEUED messages to a gateway phone.
const QueueDispatch = "sms_dispatch"

// DispatchJob is the payload of a QueueDispatch job.
type DispatchJob struct {
	MessageID string `json:"message_id"`
}

// Enqueuer schedules background jobs (implemented by the queue manager).
type Enqueuer interface {
	Enqueue(ctx context.Context, queue string, payload any, delay time.Duration) (string, error)
}

type SmsService struct {
	repo          domain.Repository
	deviceService *deviceApp.DeviceService
	gatewayClient *adapters.MobileGatewayClient
	events        eventbus.Publisher
	jobs          Enqueuer
	secrets       func(ctx context.Context, deviceID string) string
	log           zerolog.Logger
	maxRetries    int
	seq           atomic.Uint64
	callbackHosts []string
}

func NewSmsService(
	repo domain.Repository,
	deviceService *deviceApp.DeviceService,
	gatewayClient *adapters.MobileGatewayClient,
	events eventbus.Publisher,
) *SmsService {
	return &SmsService{
		repo:          repo,
		deviceService: deviceService,
		gatewayClient: gatewayClient,
		events:        events,
		log:           zerolog.Nop(),
		maxRetries:    3,
	}
}

// SetGatewaySecrets sets how to find the credential each phone expects on dispatch.
func (s *SmsService) SetGatewaySecrets(f func(ctx context.Context, deviceID string) string) {
	s.secrets = f
}

// SetJobs wires the background job queue. Without it, QUEUED messages wait for device pull.
func (s *SmsService) SetJobs(j Enqueuer) { s.jobs = j }

// SetLogger sets the service logger.
func (s *SmsService) SetLogger(l zerolog.Logger) { s.log = l.With().Str("component", "sms").Logger() }

func (s *SmsService) SetMaxRetries(n int) {
	if n >= 0 {
		s.maxRetries = n
	}
}

// SetCallbackAllowedHosts restricts callback_url hosts; empty allows any host.
func (s *SmsService) SetCallbackAllowedHosts(hosts []string) {
	s.callbackHosts = hosts
}

func (s *SmsService) nextID() string {
	n := s.seq.Add(1)
	return fmt.Sprintf("sms_%d_%d", time.Now().UnixMilli(), n)
}

// retryDelay is the wait before dispatch attempt n+1 (n = retries so far).
func retryDelay(n int) time.Duration {
	steps := []time.Duration{5 * time.Second, 15 * time.Second, 30 * time.Second, time.Minute, 2 * time.Minute}
	return steps[min(max(n-1, 0), len(steps)-1)]
}

func (s *SmsService) publish(eventType string, msg *domain.SmsMessage) {
	if s.events != nil {
		s.events.Publish(eventType, "sms", msg)
	}
}

// enqueueDispatch schedules a dispatch job; failures are logged, the reconciler retries later.
func (s *SmsService) enqueueDispatch(ctx context.Context, id string, delay time.Duration) {
	if s.jobs == nil {
		return
	}
	if _, err := s.jobs.Enqueue(ctx, QueueDispatch, DispatchJob{MessageID: id}, delay); err != nil {
		s.log.Error().Err(err).Str("message", id).Msg("enqueue dispatch job")
	}
}

// queueForLater parks msg as QUEUED and schedules a dispatch attempt after delay.
func (s *SmsService) queueForLater(ctx context.Context, msg *domain.SmsMessage, reason string, delay time.Duration) error {
	now := time.Now().UTC()
	msg.Status = domain.SmsStatusQueued
	msg.ErrorMessage = reason
	msg.UpdatedAt = now
	msg.NextAttemptAt = now.Add(delay)
	if err := s.repo.Update(ctx, msg); err != nil {
		return err
	}
	s.publish("sms.queued", msg)
	s.enqueueDispatch(ctx, msg.ID, delay)
	return nil
}

func (s *SmsService) Send(ctx context.Context, in SendSmsInput) (*domain.SmsMessage, error) {
	if err := s.validate(in); err != nil {
		return nil, err
	}
	if in.SimSlot <= 0 {
		in.SimSlot = 1
	}
	if in.Priority == "" {
		in.Priority = "high"
	}

	now := time.Now().UTC()
	msg := &domain.SmsMessage{
		ID:          s.nextID(),
		Recipient:   strings.TrimSpace(in.To),
		Body:        strings.TrimSpace(in.Message),
		SimSlot:     in.SimSlot,
		Priority:    in.Priority,
		DeviceID:    in.DeviceID,
		Status:      domain.SmsStatusSending,
		CallbackURL: strings.TrimSpace(in.CallbackURL),
		CreatedAt:   now,
		UpdatedAt:   now,
	}
	if err := s.repo.Create(ctx, msg); err != nil {
		return nil, err
	}
	s.publish("sms.created", msg)

	device, err := s.deviceService.GetAvailableGateway(ctx, in.DeviceID)
	if err != nil {
		if qerr := s.queueForLater(ctx, msg, "Gateway device not connected; queued for dispatch", 0); qerr != nil {
			return nil, qerr
		}
		return msg, nil
	}
	return msg, s.attempt(ctx, msg, device)
}

// attempt pushes msg (status SENDING) to device and records the outcome.
// An unreachable phone re-queues the message with backoff until maxRetries.
func (s *SmsService) attempt(ctx context.Context, msg *domain.SmsMessage, device *deviceDomain.Device) error {
	msg.DeviceID = device.ID
	start := time.Now()
	secret := ""
	if s.secrets != nil {
		secret = s.secrets(ctx, device.ID)
	}
	resp, dispatchErr := s.gatewayClient.DispatchToDevice(ctx, device.GetBaseURL(), secret, adapters.GatewaySendRequest{
		MessageID: msg.ID,
		To:        msg.Recipient,
		Message:   msg.Body,
		Sim:       msg.SimSlot,
		Priority:  msg.Priority,
	})
	msg.LatencyMs = time.Since(start).Milliseconds()
	msg.UpdatedAt = time.Now().UTC()

	if dispatchErr != nil {
		// Phone not reachable over HTTP (NAT, emulator, asleep): keep it queued for
		// device pull and retry with backoff, up to maxRetries.
		if resp == nil && msg.RetryCount < s.maxRetries {
			msg.RetryCount++
			return s.queueForLater(ctx, msg, "Direct push unreachable; queued for device pull: "+dispatchErr.Error(), retryDelay(msg.RetryCount))
		}
		msg.Status = domain.SmsStatusFailed
		msg.ErrorMessage = dispatchErr.Error()
		if resp != nil && resp.ErrorCode != "" {
			msg.ErrorCode = resp.ErrorCode
		}
		_ = s.repo.Update(ctx, msg)
		s.publish("sms.failed", msg)
		return dispatchErr
	}

	if resp != nil && resp.Status == "DELIVERED" {
		msg.Status = domain.SmsStatusDelivered
		t := time.Now().UTC()
		msg.DeliveredAt = &t
	} else {
		msg.Status = domain.SmsStatusSent
	}
	if resp != nil && resp.SimUsed != "" {
		msg.SimUsed = resp.SimUsed
	}
	if msg.SimUsed == "" {
		msg.SimUsed = fmt.Sprintf("SIM %d", msg.SimSlot)
	}
	msg.ErrorMessage = ""
	if err := s.repo.Update(ctx, msg); err != nil {
		return err
	}
	s.publish("sms.dispatched", msg)
	return nil
}

// HandleDispatchJob is the QueueDispatch worker. It is idempotent: a message
// that is no longer QUEUED (pulled by a device, retried, delivered) is skipped.
func (s *SmsService) HandleDispatchJob(ctx context.Context, job queue.Job) error {
	var p DispatchJob
	if err := job.Decode(&p); err != nil || p.MessageID == "" {
		return queue.Permanent(fmt.Errorf("bad dispatch payload: %s", job.Payload))
	}
	msg, err := s.repo.GetByID(ctx, p.MessageID)
	if errors.Is(err, domain.ErrSmsNotFound) {
		return queue.Permanent(err)
	}
	if err != nil {
		return err // database trouble: retry with backoff
	}
	if msg.Status != domain.SmsStatusQueued {
		return nil
	}
	if wait := time.Until(msg.NextAttemptAt); wait > 0 {
		return queue.Snooze(wait)
	}
	device, err := s.deviceService.GetAvailableGateway(ctx, msg.DeviceID)
	if err != nil {
		return queue.Snooze(5 * time.Second) // no phone online yet; does not use up retries
	}
	claimed, err := s.repo.ClaimForDispatch(ctx, msg.ID)
	if errors.Is(err, domain.ErrNotQueued) {
		return nil // a device pull or another worker took it
	}
	if err != nil {
		return err
	}
	s.publish("sms.sending", claimed)
	// A failed dispatch is a message outcome (FAILED or re-queued), not a job failure.
	_ = s.attempt(ctx, claimed, device)
	return nil
}

// Reconcile re-enqueues QUEUED messages that have no recent activity, covering
// jobs lost before they were persisted or messages imported from legacy state.
func (s *SmsService) Reconcile(ctx context.Context, idleFor time.Duration) (int, error) {
	if s.jobs == nil {
		return 0, nil
	}
	stale, err := s.repo.QueuedStale(ctx, time.Now().Add(-idleFor), 500)
	if err != nil {
		return 0, err
	}
	for _, m := range stale {
		m.UpdatedAt = time.Now().UTC() // so the next sweep skips it while the job is pending
		if err := s.repo.Update(ctx, m); err != nil {
			return 0, err
		}
		s.enqueueDispatch(ctx, m.ID, time.Until(m.NextAttemptAt))
	}
	return len(stale), nil
}

// StartReconciler runs Reconcile every interval until ctx ends.
func (s *SmsService) StartReconciler(ctx context.Context, interval, idleFor time.Duration) {
	go func() {
		t := time.NewTicker(interval)
		defer t.Stop()
		for {
			if n, err := s.Reconcile(ctx, idleFor); err != nil {
				s.log.Error().Err(err).Msg("reconcile queued messages")
			} else if n > 0 {
				s.log.Info().Int("requeued", n).Msg("re-enqueued idle QUEUED messages")
			}
			select {
			case <-ctx.Done():
				return
			case <-t.C:
			}
		}
	}()
}

func (s *SmsService) UpdateStatus(ctx context.Context, id string, status domain.SmsStatus, errorCode, errorMsg string) error {
	msg, err := s.repo.GetByID(ctx, id)
	if err != nil {
		return err
	}

	msg.Status = status
	if errorCode != "" {
		msg.ErrorCode = errorCode
	}
	if errorMsg != "" {
		msg.ErrorMessage = errorMsg
	}
	if status == domain.SmsStatusDelivered {
		now := time.Now().UTC()
		msg.DeliveredAt = &now
	}
	msg.UpdatedAt = time.Now().UTC()
	err = s.repo.Update(ctx, msg)
	if err == nil && s.events != nil {
		s.events.Publish("sms.status_update", "sms", msg)
	}
	return err
}

func (s *SmsService) GetByID(ctx context.Context, id string) (*domain.SmsMessage, error) {
	return s.repo.GetByID(ctx, id)
}

func (s *SmsService) List(ctx context.Context, filter domain.ListFilter, page, perPage int) ([]*domain.SmsMessage, int64, error) {
	return s.repo.List(ctx, filter, page, perPage)
}

func (s *SmsService) GetMetrics(ctx context.Context) (*domain.Metrics, error) {
	return s.repo.GetMetrics(ctx)
}

func (s *SmsService) Retry(ctx context.Context, id string) (*domain.SmsMessage, error) {
	msg, err := s.repo.GetByID(ctx, id)
	if err != nil {
		return nil, err
	}
	switch msg.Status {
	case domain.SmsStatusQueued:
		// Still pending: "retry" means "try now", on the same message. Creating a
		// copy would leave the original queued and the recipient would get it twice.
		now := time.Now().UTC()
		msg.NextAttemptAt = now
		msg.UpdatedAt = now
		msg.ErrorMessage = "Retry requested; dispatching now"
		if err := s.repo.Update(ctx, msg); err != nil {
			return nil, err
		}
		s.publish("sms.queued", msg)
		s.enqueueDispatch(ctx, msg.ID, 0)
		return msg, nil
	case domain.SmsStatusFailed:
		// Re-send as a new message so the failed attempt stays in the history.
	default:
		// Re-sending a SENT/DELIVERED/in-flight message would duplicate it on the recipient's phone.
		return nil, domain.ErrNotRetryable
	}

	return s.Send(ctx, SendSmsInput{
		To:          msg.Recipient,
		Message:     msg.Body,
		SimSlot:     msg.SimSlot,
		Priority:    msg.Priority,
		DeviceID:    msg.DeviceID,
		CallbackURL: msg.CallbackURL,
	})
}

// PullQueuedForDevice atomically claims queued SMS for a device that is polling/pulling.
func (s *SmsService) PullQueuedForDevice(ctx context.Context, deviceID string, limit int) ([]*domain.SmsMessage, error) {
	if strings.TrimSpace(deviceID) == "" {
		return nil, errors.New("device_id is required")
	}
	if _, err := s.deviceService.GetByID(ctx, deviceID); err != nil {
		return nil, err
	}
	claimed, err := s.repo.ClaimQueuedForDevice(ctx, deviceID, limit)
	if err != nil {
		return nil, err
	}
	if s.events != nil {
		for _, msg := range claimed {
			s.events.Publish("sms.dispatched", "sms", msg)
		}
	}
	return claimed, nil
}

// IngestOutbound records an outbound SMS originated directly on the mobile device.
func (s *SmsService) IngestOutbound(ctx context.Context, in IngestOutboundInput) (*domain.SmsMessage, error) {
	if strings.TrimSpace(in.To) == "" {
		return nil, errors.New("recipient 'to' is required")
	}
	if strings.TrimSpace(in.Message) == "" {
		return nil, errors.New("message body is required")
	}

	id := strings.TrimSpace(in.ID)
	if id == "" {
		id = s.nextID()
	}

	status := NormalizeSmsStatus(in.Status)
	if status == "" {
		status = domain.SmsStatusSending
	}

	simSlot := in.SimSlot
	if simSlot <= 0 {
		simSlot = 1
	}

	priority := strings.TrimSpace(in.Priority)
	if priority == "" {
		priority = "normal"
	}

	now := time.Now().UTC()
	if existing, err := s.repo.GetByID(ctx, id); err == nil && existing != nil {
		existing.Status = status
		if in.SimUsed != "" {
			existing.SimUsed = in.SimUsed
		}
		if in.DeviceID != "" {
			existing.DeviceID = in.DeviceID
		}
		if in.LatencyMs > 0 {
			existing.LatencyMs = in.LatencyMs
		}
		if in.ErrorCode != "" {
			existing.ErrorCode = in.ErrorCode
		}
		if in.ErrorMessage != "" {
			existing.ErrorMessage = in.ErrorMessage
		}
		if status == domain.SmsStatusDelivered && existing.DeliveredAt == nil {
			t := now
			existing.DeliveredAt = &t
		}
		existing.UpdatedAt = now
		if err := s.repo.Update(ctx, existing); err != nil {
			return nil, err
		}
		return existing, nil
	}

	msg := &domain.SmsMessage{
		ID:           id,
		Recipient:    strings.TrimSpace(in.To),
		Body:         strings.TrimSpace(in.Message),
		SimSlot:      simSlot,
		Priority:     priority,
		DeviceID:     strings.TrimSpace(in.DeviceID),
		SimUsed:      strings.TrimSpace(in.SimUsed),
		Status:       status,
		ErrorCode:    in.ErrorCode,
		ErrorMessage: in.ErrorMessage,
		LatencyMs:    in.LatencyMs,
		CreatedAt:    now,
		UpdatedAt:    now,
	}
	if status == domain.SmsStatusDelivered {
		t := now
		msg.DeliveredAt = &t
	}

	if err := s.repo.Create(ctx, msg); err != nil {
		return nil, err
	}
	if s.events != nil {
		s.events.Publish("sms.created", "sms", msg)
	}
	return msg, nil
}

// NormalizeSmsStatus maps mobile/external status strings into canonical SmsStatus values.
func NormalizeSmsStatus(raw string) domain.SmsStatus {
	switch strings.ToUpper(strings.TrimSpace(raw)) {
	case "DELIVERED":
		return domain.SmsStatusDelivered
	case "SENT":
		return domain.SmsStatusSent
	case "FAILED", "DELIVERYFAILED", "DELIVERY_FAILED":
		return domain.SmsStatusFailed
	case "SENDING", "PROCESSING":
		return domain.SmsStatusSending
	case "QUEUED":
		return domain.SmsStatusQueued
	default:
		return domain.SmsStatus(strings.ToUpper(strings.TrimSpace(raw)))
	}
}
