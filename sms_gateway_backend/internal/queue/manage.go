package queue

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"sms_gateway_backend/platform/database"
)

// Stats describes one queue for the management API.
type Stats struct {
	Name         string     `json:"name"`
	Paused       bool       `json:"paused"`
	Concurrency  int        `json:"concurrency"`
	MaxAttempts  int        `json:"max_attempts"`
	Pending      uint64     `json:"pending"`     // waiting in JetStream (includes delayed retries)
	InFlight     int        `json:"in_flight"`   // being handled right now
	AckPending   int        `json:"ack_pending"` // delivered, not yet acked (incl. snoozed)
	Redelivered  int        `json:"redelivered"`
	Processed    uint64     `json:"processed"`
	Retried      uint64     `json:"retried"`
	Snoozed      uint64     `json:"snoozed"`
	DeadLetters  int        `json:"dead_letters"`
	LastError    string     `json:"last_error,omitempty"`
	LastErrorAt  *time.Time `json:"last_error_at,omitempty"`
	LastDoneAt   *time.Time `json:"last_done_at,omitempty"`
	BackoffSteps []string   `json:"backoff"`
}

func (m *Manager) Names() []string { return append([]string(nil), m.order...) }

func (m *Manager) Stats(ctx context.Context) ([]Stats, error) {
	out := make([]Stats, 0, len(m.order))
	for _, n := range m.order {
		s, err := m.statsFor(ctx, n)
		if err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, nil
}

func (m *Manager) statsFor(ctx context.Context, name string) (Stats, error) {
	w, ok := m.workers[name]
	if !ok {
		return Stats{}, ErrUnknownQueue
	}
	s := Stats{
		Name: name, Paused: w.paused.Load(), Concurrency: int(w.concurrency.Load()), MaxAttempts: w.cfg.MaxAttempts,
		InFlight: int(w.inflight.Load()), Processed: w.processed.Load(), Retried: w.retried.Load(), Snoozed: w.snoozed.Load(),
	}
	for _, d := range w.cfg.Backoff {
		s.BackoffSteps = append(s.BackoffSteps, d.String())
	}
	w.mu.Lock()
	s.LastError = w.lastError
	if !w.lastErrorAt.IsZero() {
		t := w.lastErrorAt
		s.LastErrorAt = &t
	}
	if !w.lastDoneAt.IsZero() {
		t := w.lastDoneAt
		s.LastDoneAt = &t
	}
	w.mu.Unlock()
	if w.consumer != nil {
		info, err := w.consumer.Info(ctx)
		if err != nil {
			return s, fmt.Errorf("consumer info %s: %w", name, err)
		}
		s.Pending, s.AckPending, s.Redelivered = info.NumPending, info.NumAckPending, info.NumRedelivered
	}
	if m.dead != nil {
		n, err := m.dead.Count(ctx, name)
		if err != nil {
			return s, err
		}
		s.DeadLetters = n
	}
	return s, nil
}

// Update pauses/resumes a queue and/or changes its concurrency (1..64).
func (m *Manager) Update(ctx context.Context, name string, paused *bool, concurrency *int) (Stats, error) {
	w, ok := m.workers[name]
	if !ok {
		return Stats{}, ErrUnknownQueue
	}
	if concurrency != nil {
		if *concurrency < 1 || *concurrency > maxConcurrent {
			return Stats{}, fmt.Errorf("concurrency must be between 1 and %d", maxConcurrent)
		}
		w.concurrency.Store(int32(*concurrency))
	}
	if paused != nil {
		w.paused.Store(*paused)
	}
	m.log.Info().Str("queue", name).Bool("paused", w.paused.Load()).Int32("concurrency", w.concurrency.Load()).Msg("queue updated")
	return m.statsFor(ctx, name)
}

// RetryDead re-enqueues a dead letter as a fresh job (attempt 0) and removes it.
func (m *Manager) RetryDead(ctx context.Context, id int64) (string, error) {
	d, err := m.dead.Get(ctx, id)
	if err != nil {
		return "", err
	}
	var job Job
	if err := json.Unmarshal([]byte(d.Payload), &job); err != nil || job.Queue == "" {
		return "", errors.New("dead letter payload is not a job and cannot be retried")
	}
	if _, ok := m.workers[job.Queue]; !ok {
		return "", ErrUnknownQueue
	}
	job.Attempt, job.NotBefore = 0, 0
	job.ID = job.ID + "-r" + fmt.Sprint(time.Now().UnixMilli())
	if err := m.publish(ctx, job); err != nil {
		return "", err
	}
	return job.ID, m.dead.Delete(ctx, id)
}

func (m *Manager) Dead() *DeadStore { return m.dead }

// ---------- dead-letter store (SQLite) ----------

var ErrDeadNotFound = errors.New("dead letter not found")

type DeadJob struct {
	ID       int64     `json:"id"`
	Queue    string    `json:"queue"`
	Payload  string    `json:"payload"`
	Error    string    `json:"error"`
	Attempts int       `json:"attempts"`
	FailedAt time.Time `json:"failed_at"`
}

type DeadStore struct{ db *sql.DB }

func NewDeadStore(db *sql.DB) *DeadStore { return &DeadStore{db: db} }

func (s *DeadStore) Add(ctx context.Context, queue string, payload []byte, errMsg string, attempts int) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO dead_jobs(queue, payload, error, attempts, failed_at) VALUES (?,?,?,?,?)`,
		queue, string(payload), errMsg, attempts, time.Now().UnixMilli())
	return err
}

func (s *DeadStore) Count(ctx context.Context, queue string) (int, error) {
	var n int
	err := s.db.QueryRowContext(ctx, `SELECT COUNT(1) FROM dead_jobs WHERE queue = ?`, queue).Scan(&n)
	return n, err
}

func (s *DeadStore) List(ctx context.Context, queue string, limit int) ([]DeadJob, error) {
	if limit <= 0 || limit > 500 {
		limit = 100
	}
	rows, err := s.db.QueryContext(ctx, `SELECT id, queue, payload, error, attempts, failed_at FROM dead_jobs WHERE (? = '' OR queue = ?) ORDER BY failed_at DESC, id DESC LIMIT ?`, queue, queue, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []DeadJob{}
	for rows.Next() {
		var d DeadJob
		var at int64
		if err := rows.Scan(&d.ID, &d.Queue, &d.Payload, &d.Error, &d.Attempts, &at); err != nil {
			return nil, err
		}
		d.FailedAt = database.FromMillis(at)
		out = append(out, d)
	}
	return out, rows.Err()
}

func (s *DeadStore) Get(ctx context.Context, id int64) (DeadJob, error) {
	var d DeadJob
	var at int64
	err := s.db.QueryRowContext(ctx, `SELECT id, queue, payload, error, attempts, failed_at FROM dead_jobs WHERE id = ?`, id).
		Scan(&d.ID, &d.Queue, &d.Payload, &d.Error, &d.Attempts, &at)
	if errors.Is(err, sql.ErrNoRows) {
		return d, ErrDeadNotFound
	}
	d.FailedAt = database.FromMillis(at)
	return d, err
}

func (s *DeadStore) Delete(ctx context.Context, id int64) error {
	res, err := s.db.ExecContext(ctx, `DELETE FROM dead_jobs WHERE id = ?`, id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrDeadNotFound
	}
	return nil
}
