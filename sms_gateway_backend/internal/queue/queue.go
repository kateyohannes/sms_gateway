// Package queue is a persistent job queue on embedded NATS JetStream with
// in-process worker pools.
//
// Every queue is a durable JetStream consumer on the GW_JOBS work-queue stream,
// so jobs survive restarts. Workers fetch with explicit acks; a handler result
// decides what happens next:
//
//	nil            → ack (done)
//	Snooze(d)      → redeliver after d, attempt count unchanged (e.g. no device online)
//	Permanent(err) → move to the dead-letter table now
//	any other err  → retry with backoff; after MaxAttempts → dead-letter table
//
// Retries are republished with attempt+1 and a not-before time, so the attempt
// count lives in the job itself, not in JetStream's delivery counter (which
// snoozes would inflate). Handlers must be idempotent: a crash between
// republish and ack can deliver a job twice.
package queue

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"
	"time"

	"github.com/google/uuid"
	"github.com/nats-io/nats.go"
	"github.com/nats-io/nats.go/jetstream"
	"github.com/rs/zerolog"
)

const (
	StreamName    = "GW_JOBS"
	subjectPrefix = "jobs."
	maxConcurrent = 64
)

var ErrUnknownQueue = errors.New("unknown queue")

// Job is what a handler receives.
type Job struct {
	ID         string          `json:"id"`
	Queue      string          `json:"queue"`
	Attempt    int             `json:"attempt"` // 0 on first try
	NotBefore  int64           `json:"not_before,omitempty"`
	EnqueuedAt int64           `json:"enqueued_at"`
	Payload    json.RawMessage `json:"payload"`
}

// Decode unmarshals the payload into v.
func (j Job) Decode(v any) error { return json.Unmarshal(j.Payload, v) }

// Handler processes one job.
type Handler func(ctx context.Context, job Job) error

type snoozeErr struct{ d time.Duration }

func (s snoozeErr) Error() string { return "snoozed for " + s.d.String() }

// Snooze asks for redelivery after d without counting an attempt.
func Snooze(d time.Duration) error { return snoozeErr{d} }

type permanentErr struct{ err error }

func (p permanentErr) Error() string { return p.err.Error() }
func (p permanentErr) Unwrap() error { return p.err }

// Permanent marks a failure that retrying cannot fix.
func Permanent(err error) error { return permanentErr{err} }

// Config defines one queue.
type Config struct {
	Name        string
	Concurrency int
	MaxAttempts int             // total tries before dead-lettering (>= 1)
	Backoff     []time.Duration // delay before retry n (last value repeats)
	Timeout     time.Duration   // per-job handler timeout
	Handler     Handler
}

type worker struct {
	cfg         Config
	consumer    jetstream.Consumer
	concurrency atomic.Int32
	paused      atomic.Bool
	inflight    atomic.Int32

	processed, retried, snoozed, dead atomic.Uint64
	mu                                sync.Mutex
	lastError                         string
	lastErrorAt, lastDoneAt           time.Time
}

// Manager owns the stream, the queues and their worker pools.
type Manager struct {
	js      jetstream.JetStream
	dead    *DeadStore
	log     zerolog.Logger
	workers map[string]*worker
	order   []string
	wg      sync.WaitGroup
	cancel  context.CancelFunc
	now     func() time.Time
}

func NewManager(js jetstream.JetStream, dead *DeadStore, log zerolog.Logger) *Manager {
	return &Manager{js: js, dead: dead, log: log.With().Str("component", "queue").Logger(), workers: map[string]*worker{}, now: time.Now}
}

// Define registers a queue. Call before Start.
func (m *Manager) Define(cfg Config) {
	if cfg.Concurrency <= 0 {
		cfg.Concurrency = 1
	}
	if cfg.MaxAttempts <= 0 {
		cfg.MaxAttempts = 5
	}
	if len(cfg.Backoff) == 0 {
		cfg.Backoff = []time.Duration{2 * time.Second, 10 * time.Second, 30 * time.Second, time.Minute, 5 * time.Minute}
	}
	if cfg.Timeout <= 0 {
		cfg.Timeout = time.Minute
	}
	w := &worker{cfg: cfg}
	w.concurrency.Store(int32(min(cfg.Concurrency, maxConcurrent)))
	m.workers[cfg.Name] = w
	m.order = append(m.order, cfg.Name)
}

// Start creates the stream and consumers and launches the worker pools.
func (m *Manager) Start(ctx context.Context) error {
	subjects := make([]string, 0, len(m.order))
	for _, n := range m.order {
		subjects = append(subjects, subjectPrefix+n)
	}
	stream, err := m.js.CreateOrUpdateStream(ctx, jetstream.StreamConfig{
		Name:        StreamName,
		Description: "SMS gateway background jobs",
		Subjects:    subjects,
		Retention:   jetstream.WorkQueuePolicy,
		Storage:     jetstream.FileStorage,
		MaxAge:      7 * 24 * time.Hour,
		Duplicates:  2 * time.Minute,
	})
	if err != nil {
		return fmt.Errorf("queue stream: %w", err)
	}
	runCtx, cancel := context.WithCancel(context.Background())
	m.cancel = cancel
	for _, n := range m.order {
		w := m.workers[n]
		cons, err := stream.CreateOrUpdateConsumer(ctx, jetstream.ConsumerConfig{
			Durable:       n,
			FilterSubject: subjectPrefix + n,
			AckPolicy:     jetstream.AckExplicitPolicy,
			AckWait:       w.cfg.Timeout + 30*time.Second,
			MaxDeliver:    -1, // attempts are counted in the job itself
			MaxAckPending: 1000,
		})
		if err != nil {
			cancel()
			return fmt.Errorf("queue %s consumer: %w", n, err)
		}
		w.consumer = cons
		m.wg.Add(1)
		go m.loop(runCtx, w)
	}
	m.log.Info().Strs("queues", m.order).Msg("queue workers started")
	return nil
}

// Stop stops fetching and waits (up to ctx) for in-flight jobs to finish.
func (m *Manager) Stop(ctx context.Context) {
	if m.cancel != nil {
		m.cancel()
	}
	done := make(chan struct{})
	go func() { m.wg.Wait(); close(done) }()
	select {
	case <-done:
	case <-ctx.Done():
		m.log.Warn().Msg("queue stop timed out; unacked jobs will be redelivered on next start")
	}
}

// Enqueue adds a job; delay > 0 makes it eligible only after that time.
func (m *Manager) Enqueue(ctx context.Context, queue string, payload any, delay time.Duration) (string, error) {
	if _, ok := m.workers[queue]; !ok {
		return "", fmt.Errorf("%w: %s", ErrUnknownQueue, queue)
	}
	raw, err := json.Marshal(payload)
	if err != nil {
		return "", err
	}
	job := Job{ID: uuid.NewString(), Queue: queue, EnqueuedAt: m.now().UnixMilli(), Payload: raw}
	if delay > 0 {
		job.NotBefore = m.now().Add(delay).UnixMilli()
	}
	return job.ID, m.publish(ctx, job)
}

func (m *Manager) publish(ctx context.Context, job Job) error {
	body, _ := json.Marshal(job)
	msg := &nats.Msg{Subject: subjectPrefix + job.Queue, Data: body, Header: nats.Header{}}
	msg.Header.Set(jetstream.MsgIDHeader, fmt.Sprintf("%s-%d", job.ID, job.Attempt))
	_, err := m.js.PublishMsg(ctx, msg)
	return err
}

func (m *Manager) loop(ctx context.Context, w *worker) {
	defer m.wg.Done()
	var jobs sync.WaitGroup
	defer jobs.Wait()
	for ctx.Err() == nil {
		free := int(w.concurrency.Load() - w.inflight.Load())
		if w.paused.Load() || free <= 0 {
			sleep(ctx, 100*time.Millisecond)
			continue
		}
		batch, err := w.consumer.Fetch(free, jetstream.FetchMaxWait(time.Second))
		if err != nil {
			if ctx.Err() == nil {
				m.log.Warn().Err(err).Str("queue", w.cfg.Name).Msg("fetch failed")
				sleep(ctx, time.Second)
			}
			continue
		}
		for msg := range batch.Messages() {
			w.inflight.Add(1)
			jobs.Add(1)
			go func(msg jetstream.Msg) {
				defer jobs.Done()
				defer w.inflight.Add(-1)
				m.handle(ctx, w, msg)
			}(msg)
		}
	}
}

func (m *Manager) handle(ctx context.Context, w *worker, msg jetstream.Msg) {
	var job Job
	if err := json.Unmarshal(msg.Data(), &job); err != nil {
		m.deadLetter(w, Job{Queue: w.cfg.Name, Payload: msg.Data()}, fmt.Errorf("undecodable job: %w", err))
		_ = msg.Term()
		return
	}
	if wait := time.Until(time.UnixMilli(job.NotBefore)); job.NotBefore > 0 && wait > 0 {
		_ = msg.NakWithDelay(min(wait, 5*time.Minute))
		return
	}

	// Jobs run to completion even during shutdown (bounded by the handler timeout).
	jctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), w.cfg.Timeout)
	err := safeCall(jctx, w.cfg.Handler, job)
	cancel()

	log := m.log.With().Str("queue", job.Queue).Str("job", job.ID).Int("attempt", job.Attempt).Logger()
	var sn snoozeErr
	var perm permanentErr
	switch {
	case err == nil:
		_ = msg.Ack()
		w.processed.Add(1)
		w.mu.Lock()
		w.lastDoneAt = m.now()
		w.mu.Unlock()
		log.Debug().Msg("job done")
	case errors.As(err, &sn):
		w.snoozed.Add(1)
		_ = msg.NakWithDelay(sn.d)
	case errors.As(err, &perm) || job.Attempt+1 >= w.cfg.MaxAttempts:
		m.deadLetter(w, job, err)
		_ = msg.Ack()
		log.Warn().Err(err).Msg("job moved to dead letters")
	default:
		w.recordError(err, m.now())
		delay := w.cfg.Backoff[min(job.Attempt, len(w.cfg.Backoff)-1)]
		next := job
		next.Attempt++
		next.NotBefore = m.now().Add(delay).UnixMilli()
		if perr := m.publish(context.WithoutCancel(ctx), next); perr != nil {
			// Could not schedule the retry; let JetStream redeliver this copy instead.
			_ = msg.NakWithDelay(delay)
			log.Error().Err(perr).Msg("republish for retry failed")
			return
		}
		_ = msg.Ack()
		w.retried.Add(1)
		log.Info().Err(err).Dur("retry_in", delay).Msg("job failed; retry scheduled")
	}
}

func (m *Manager) deadLetter(w *worker, job Job, err error) {
	w.dead.Add(1)
	w.recordError(err, m.now())
	body, _ := json.Marshal(job)
	if m.dead != nil {
		if derr := m.dead.Add(context.Background(), job.Queue, body, err.Error(), job.Attempt+1); derr != nil {
			m.log.Error().Err(derr).Str("queue", job.Queue).Msg("store dead letter")
		}
	}
}

func (w *worker) recordError(err error, at time.Time) {
	w.mu.Lock()
	w.lastError, w.lastErrorAt = err.Error(), at
	w.mu.Unlock()
}

func safeCall(ctx context.Context, h Handler, job Job) (err error) {
	defer func() {
		if r := recover(); r != nil {
			err = fmt.Errorf("handler panic: %v", r)
		}
	}()
	return h(ctx, job)
}

func sleep(ctx context.Context, d time.Duration) {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
	case <-t.C:
	}
}
