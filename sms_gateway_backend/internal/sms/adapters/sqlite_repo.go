package adapters

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"sync/atomic"
	"time"

	"sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/pkg/phone"
	db "sms_gateway_backend/platform/database"
)

// SQLiteSmsRepository stores outbound messages in SQLite.
type SQLiteSmsRepository struct {
	db      *sql.DB
	version atomic.Uint64
}

func NewSQLiteSmsRepository(conn *sql.DB) *SQLiteSmsRepository {
	return &SQLiteSmsRepository{db: conn}
}

const smsColumns = `id, recipient, body, sim_slot, priority, device_id, sim_used, status, error_code, error_message,
	latency_ms, retry_count, callback_url, next_attempt_at, created_at, updated_at, delivered_at`

type scanner interface{ Scan(dest ...any) error }

func scanSms(row scanner) (*domain.SmsMessage, error) {
	var m domain.SmsMessage
	var status string
	var next, created, updated int64
	var delivered sql.NullInt64
	if err := row.Scan(&m.ID, &m.Recipient, &m.Body, &m.SimSlot, &m.Priority, &m.DeviceID, &m.SimUsed, &status,
		&m.ErrorCode, &m.ErrorMessage, &m.LatencyMs, &m.RetryCount, &m.CallbackURL, &next, &created, &updated, &delivered); err != nil {
		return nil, err
	}
	m.Status = domain.SmsStatus(status)
	m.NextAttemptAt = db.FromMillis(next)
	m.CreatedAt = db.FromMillis(created)
	m.UpdatedAt = db.FromMillis(updated)
	m.DeliveredAt = db.NullMillis(delivered)
	return &m, nil
}

func (r *SQLiteSmsRepository) query(ctx context.Context, q string, args ...any) ([]*domain.SmsMessage, error) {
	rows, err := r.db.QueryContext(ctx, q, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []*domain.SmsMessage{}
	for rows.Next() {
		m, err := scanSms(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

func (r *SQLiteSmsRepository) Version() uint64 { return r.version.Load() }

func (r *SQLiteSmsRepository) Create(ctx context.Context, m *domain.SmsMessage) error {
	_, err := r.db.ExecContext(ctx, `INSERT INTO sms_messages (`+smsColumns+`, recipient_key)
		VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
		m.ID, m.Recipient, m.Body, m.SimSlot, m.Priority, m.DeviceID, m.SimUsed, string(m.Status), m.ErrorCode, m.ErrorMessage,
		m.LatencyMs, m.RetryCount, m.CallbackURL, db.ToMillis(m.NextAttemptAt), db.ToMillis(m.CreatedAt), db.ToMillis(m.UpdatedAt),
		db.MillisPtr(m.DeliveredAt), phone.Key(m.Recipient))
	if err == nil {
		r.version.Add(1)
	}
	return err
}

func (r *SQLiteSmsRepository) Update(ctx context.Context, m *domain.SmsMessage) error {
	res, err := r.db.ExecContext(ctx, `UPDATE sms_messages SET recipient=?, recipient_key=?, body=?, sim_slot=?, priority=?,
		device_id=?, sim_used=?, status=?, error_code=?, error_message=?, latency_ms=?, retry_count=?, callback_url=?,
		next_attempt_at=?, updated_at=?, delivered_at=? WHERE id=?`,
		m.Recipient, phone.Key(m.Recipient), m.Body, m.SimSlot, m.Priority, m.DeviceID, m.SimUsed, string(m.Status),
		m.ErrorCode, m.ErrorMessage, m.LatencyMs, m.RetryCount, m.CallbackURL, db.ToMillis(m.NextAttemptAt),
		db.ToMillis(m.UpdatedAt), db.MillisPtr(m.DeliveredAt), m.ID)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return domain.ErrSmsNotFound
	}
	r.version.Add(1)
	return nil
}

func (r *SQLiteSmsRepository) GetByID(ctx context.Context, id string) (*domain.SmsMessage, error) {
	m, err := scanSms(r.db.QueryRowContext(ctx, `SELECT `+smsColumns+` FROM sms_messages WHERE id = ?`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, domain.ErrSmsNotFound
	}
	return m, err
}

func (r *SQLiteSmsRepository) List(ctx context.Context, f domain.ListFilter, page, perPage int) ([]*domain.SmsMessage, int64, error) {
	if page <= 0 {
		page = 1
	}
	if perPage <= 0 {
		perPage = 20
	}
	where := []string{"1=1"}
	args := []any{}
	if f.Status != "" {
		where = append(where, "status = ?")
		args = append(args, strings.ToUpper(f.Status))
	}
	if f.Recipient != "" {
		where = append(where, "recipient LIKE ? ESCAPE '\\'")
		args = append(args, "%"+likeEscape(f.Recipient)+"%")
	}
	if f.DeviceID != "" {
		where = append(where, "device_id = ?")
		args = append(args, f.DeviceID)
	}
	cond := strings.Join(where, " AND ")
	var total int64
	if err := r.db.QueryRowContext(ctx, `SELECT COUNT(1) FROM sms_messages WHERE `+cond, args...).Scan(&total); err != nil {
		return nil, 0, err
	}
	list, err := r.query(ctx, `SELECT `+smsColumns+` FROM sms_messages WHERE `+cond+
		` ORDER BY created_at DESC, id DESC LIMIT ? OFFSET ?`, append(args, perPage, (page-1)*perPage)...)
	return list, total, err
}

func likeEscape(s string) string {
	return strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`).Replace(s)
}

// ClaimQueuedForDevice atomically hands up to limit QUEUED messages (FIFO) to a pulling device.
func (r *SQLiteSmsRepository) ClaimQueuedForDevice(ctx context.Context, deviceID string, limit int) ([]*domain.SmsMessage, error) {
	if limit <= 0 {
		limit = 10
	}
	now := time.Now().UnixMilli()
	list, err := r.query(ctx, `UPDATE sms_messages SET status = 'SENDING', device_id = ?, updated_at = ?
		WHERE id IN (SELECT id FROM sms_messages WHERE status = 'QUEUED' AND (device_id = '' OR device_id = ?)
		             ORDER BY created_at ASC, id ASC LIMIT ?)
		RETURNING `+smsColumns, deviceID, now, deviceID, limit)
	if err == nil && len(list) > 0 {
		r.version.Add(1)
	}
	return list, err
}

func (r *SQLiteSmsRepository) ClaimForDispatch(ctx context.Context, id string) (*domain.SmsMessage, error) {
	m, err := scanSms(r.db.QueryRowContext(ctx, `UPDATE sms_messages SET status = 'SENDING', updated_at = ?
		WHERE id = ? AND status = 'QUEUED' RETURNING `+smsColumns, time.Now().UnixMilli(), id))
	if errors.Is(err, sql.ErrNoRows) {
		if _, gerr := r.GetByID(ctx, id); errors.Is(gerr, domain.ErrSmsNotFound) {
			return nil, domain.ErrSmsNotFound
		}
		return nil, domain.ErrNotQueued
	}
	if err == nil {
		r.version.Add(1)
	}
	return m, err
}

func (r *SQLiteSmsRepository) QueuedStale(ctx context.Context, before time.Time, limit int) ([]*domain.SmsMessage, error) {
	return r.query(ctx, `SELECT `+smsColumns+` FROM sms_messages WHERE status = 'QUEUED' AND updated_at < ?
		ORDER BY created_at ASC LIMIT ?`, before.UnixMilli(), limit)
}

func (r *SQLiteSmsRepository) All(ctx context.Context) ([]*domain.SmsMessage, error) {
	return r.query(ctx, `SELECT `+smsColumns+` FROM sms_messages ORDER BY created_at DESC, id DESC`)
}

func (r *SQLiteSmsRepository) CreatedBetween(ctx context.Context, from, to time.Time) ([]*domain.SmsMessage, error) {
	return r.query(ctx, `SELECT `+smsColumns+` FROM sms_messages WHERE created_at >= ? AND created_at < ?
		ORDER BY created_at DESC, id DESC`, from.UnixMilli(), to.UnixMilli())
}

func (r *SQLiteSmsRepository) ByRecipientKey(ctx context.Context, key string) ([]*domain.SmsMessage, error) {
	return r.query(ctx, `SELECT `+smsColumns+` FROM sms_messages WHERE recipient_key = ? ORDER BY created_at ASC, id ASC`, key)
}

func (r *SQLiteSmsRepository) GetMetrics(ctx context.Context) (*domain.Metrics, error) {
	var m domain.Metrics
	var avg sql.NullFloat64
	err := r.db.QueryRowContext(ctx, `SELECT
		COUNT(1),
		COALESCE(SUM(status IN ('SENT','DELIVERED')), 0),
		COALESCE(SUM(status = 'DELIVERED'), 0),
		COALESCE(SUM(status = 'FAILED'), 0),
		COALESCE(SUM(status = 'QUEUED'), 0),
		AVG(NULLIF(latency_ms, 0))
		FROM sms_messages`).Scan(&m.TotalProcessed, &m.TotalSent, &m.TotalDelivered, &m.TotalFailed, &m.TotalQueued, &avg)
	if err != nil {
		return nil, err
	}
	if m.TotalProcessed > 0 {
		m.DeliveryRate = float64(m.TotalSent) / float64(m.TotalProcessed) * 100
	}
	m.AvgLatencyMs = avg.Float64
	return &m, nil
}

// Import inserts messages that do not exist yet (legacy JSON migration). Returns rows added.
func (r *SQLiteSmsRepository) Import(ctx context.Context, msgs []*domain.SmsMessage) (int, error) {
	added := 0
	for _, m := range msgs {
		if m == nil || m.ID == "" {
			continue
		}
		if _, err := r.GetByID(ctx, m.ID); err == nil {
			continue
		}
		if m.CreatedAt.IsZero() {
			m.CreatedAt = time.Now().UTC()
		}
		if m.UpdatedAt.IsZero() {
			m.UpdatedAt = m.CreatedAt
		}
		if err := r.Create(ctx, m); err != nil {
			return added, err
		}
		added++
	}
	return added, nil
}
