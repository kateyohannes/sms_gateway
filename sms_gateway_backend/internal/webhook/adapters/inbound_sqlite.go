// Package adapters persists inbound (received) SMS.
package adapters

import (
	"context"
	"database/sql"
	"sync/atomic"
	"time"

	"sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/phone"
	db "sms_gateway_backend/platform/database"
)

// InboundStore keeps received SMS in SQLite, newest first, trimmed to a retention count.
type InboundStore struct {
	db        *sql.DB
	retention int
	version   atomic.Uint64
	inserts   atomic.Uint64
}

func NewInboundStore(conn *sql.DB, retention int) *InboundStore {
	if retention <= 0 {
		retention = 10000
	}
	return &InboundStore{db: conn, retention: retention}
}

const inboundColumns = `id, sender, body, device_ts, subscription_id, device_id, sim_slot, received_at`

func (s *InboundStore) Version() uint64 { return s.version.Load() }

// Add stores one inbound SMS (duplicate ids are ignored: phones may resend).
func (s *InboundStore) Add(ctx context.Context, in *domain.IncomingSmsEvent) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO inbound_sms (`+inboundColumns+`, sender_key) VALUES (?,?,?,?,?,?,?,?,?)
		ON CONFLICT(id) DO NOTHING`,
		in.ID, in.Sender, in.Body, in.Timestamp, in.SubscriptionID, in.DeviceID, in.SimSlot, db.ToMillis(in.ReceivedAt), phone.Key(in.Sender))
	if err != nil {
		return err
	}
	s.version.Add(1)
	// Trim occasionally rather than on every insert.
	if s.inserts.Add(1)%100 == 0 {
		_ = s.Prune(ctx)
	}
	return nil
}

// Prune deletes everything beyond the newest `retention` rows.
func (s *InboundStore) Prune(ctx context.Context) error {
	_, err := s.db.ExecContext(ctx, `DELETE FROM inbound_sms WHERE id IN (
		SELECT id FROM inbound_sms ORDER BY received_at DESC, id DESC LIMIT -1 OFFSET ?)`, s.retention)
	return err
}

func (s *InboundStore) scan(rows *sql.Rows) ([]*domain.IncomingSmsEvent, error) {
	defer rows.Close()
	out := []*domain.IncomingSmsEvent{}
	for rows.Next() {
		var e domain.IncomingSmsEvent
		var received int64
		if err := rows.Scan(&e.ID, &e.Sender, &e.Body, &e.Timestamp, &e.SubscriptionID, &e.DeviceID, &e.SimSlot, &received); err != nil {
			return nil, err
		}
		e.Event = "sms.received"
		e.ReceivedAt = db.FromMillis(received)
		out = append(out, &e)
	}
	return out, rows.Err()
}

// List returns the newest `limit` inbound SMS (limit <= 0: up to the retention count).
func (s *InboundStore) List(ctx context.Context, limit int) ([]*domain.IncomingSmsEvent, error) {
	if limit <= 0 || limit > s.retention {
		limit = s.retention
	}
	rows, err := s.db.QueryContext(ctx, `SELECT `+inboundColumns+` FROM inbound_sms ORDER BY received_at DESC, id DESC LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	return s.scan(rows)
}

// Between returns inbound SMS received in [from, to).
func (s *InboundStore) Between(ctx context.Context, from, to time.Time) ([]*domain.IncomingSmsEvent, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT `+inboundColumns+` FROM inbound_sms WHERE received_at >= ? AND received_at < ?
		ORDER BY received_at DESC`, from.UnixMilli(), to.UnixMilli())
	if err != nil {
		return nil, err
	}
	return s.scan(rows)
}

// BySenderKey returns every inbound SMS from one subscriber, oldest first.
func (s *InboundStore) BySenderKey(ctx context.Context, key string) ([]*domain.IncomingSmsEvent, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT `+inboundColumns+` FROM inbound_sms WHERE sender_key = ? ORDER BY received_at ASC`, key)
	if err != nil {
		return nil, err
	}
	return s.scan(rows)
}

// Import inserts legacy events that do not exist yet.
func (s *InboundStore) Import(ctx context.Context, events []*domain.IncomingSmsEvent) (int, error) {
	added := 0
	for _, e := range events {
		if e == nil || e.ID == "" {
			continue
		}
		if e.ReceivedAt.IsZero() {
			e.ReceivedAt = time.UnixMilli(e.Timestamp).UTC()
		}
		res, err := s.db.ExecContext(ctx, `INSERT INTO inbound_sms (`+inboundColumns+`, sender_key) VALUES (?,?,?,?,?,?,?,?,?)
			ON CONFLICT(id) DO NOTHING`,
			e.ID, e.Sender, e.Body, e.Timestamp, e.SubscriptionID, e.DeviceID, e.SimSlot, db.ToMillis(e.ReceivedAt), phone.Key(e.Sender))
		if err != nil {
			return added, err
		}
		if n, _ := res.RowsAffected(); n > 0 {
			added++
		}
	}
	s.version.Add(1)
	return added, nil
}
