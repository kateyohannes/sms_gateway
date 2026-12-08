package adapters

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"time"

	"sms_gateway_backend/internal/device/domain"
	db "sms_gateway_backend/platform/database"
)

var ErrNoOnlineDevice = errors.New("no online mobile gateway devices available")

// SQLiteDeviceRepository stores gateway devices in SQLite.
type SQLiteDeviceRepository struct{ db *sql.DB }

func NewSQLiteDeviceRepository(conn *sql.DB) *SQLiteDeviceRepository {
	return &SQLiteDeviceRepository{db: conn}
}

// deviceColumns are the writable columns used by INSERT; selectColumns adds the
// enrollment columns, which only SetToken writes.
const deviceColumns = `id, name, ip_address, port, status, battery_level, signal_strength, sim_slots,
	active_sim_count, uptime_sec, last_heartbeat, created_at, updated_at`

const selectColumns = deviceColumns + `, token_hash, enrolled_at`

func scanDevice(row interface{ Scan(...any) error }) (*domain.Device, error) {
	var d domain.Device
	var status, sims string
	var hb, created, updated, enrolled int64
	if err := row.Scan(&d.ID, &d.Name, &d.IPAddress, &d.Port, &status, &d.BatteryLevel, &d.SignalStrength, &sims,
		&d.ActiveSimCount, &d.UptimeSec, &hb, &created, &updated, &d.TokenHash, &enrolled); err != nil {
		return nil, err
	}
	if d.TokenHash != "" {
		d.Enrolled = true
		t := db.FromMillis(enrolled)
		d.EnrolledAt = &t
	}
	d.Status = domain.DeviceStatus(status)
	_ = json.Unmarshal([]byte(sims), &d.SimSlots)
	d.LastHeartbeat, d.CreatedAt, d.UpdatedAt = db.FromMillis(hb), db.FromMillis(created), db.FromMillis(updated)
	return &d, nil
}

func (r *SQLiteDeviceRepository) query(ctx context.Context, q string, args ...any) ([]*domain.Device, error) {
	rows, err := r.db.QueryContext(ctx, q, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []*domain.Device{}
	for rows.Next() {
		d, err := scanDevice(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, d)
	}
	return out, rows.Err()
}

func simsJSON(s []domain.SimInfo) string {
	if s == nil {
		return "[]"
	}
	b, _ := json.Marshal(s)
	return string(b)
}

// Upsert registers or re-registers a device; created_at is preserved on re-registration.
func (r *SQLiteDeviceRepository) Upsert(ctx context.Context, d *domain.Device) error {
	now := time.Now().UTC()
	d.UpdatedAt, d.LastHeartbeat = now, now
	if d.CreatedAt.IsZero() {
		d.CreatedAt = now
	}
	err := r.db.QueryRowContext(ctx, `INSERT INTO devices (`+deviceColumns+`) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
		ON CONFLICT(id) DO UPDATE SET name=excluded.name, ip_address=excluded.ip_address, port=excluded.port,
			status=excluded.status, battery_level=excluded.battery_level, signal_strength=excluded.signal_strength,
			sim_slots=excluded.sim_slots, active_sim_count=excluded.active_sim_count, uptime_sec=excluded.uptime_sec,
			last_heartbeat=excluded.last_heartbeat, updated_at=excluded.updated_at
		RETURNING created_at`, // token_hash / enrolled_at are untouched: re-registering keeps the device's token
		d.ID, d.Name, d.IPAddress, d.Port, string(d.Status), d.BatteryLevel, d.SignalStrength, simsJSON(d.SimSlots),
		d.ActiveSimCount, d.UptimeSec, now.UnixMilli(), db.ToMillis(d.CreatedAt), now.UnixMilli()).Scan(new(int64))
	if err != nil {
		return err
	}
	if stored, gerr := r.GetByID(ctx, d.ID); gerr == nil {
		d.CreatedAt = stored.CreatedAt
	}
	return nil
}

func (r *SQLiteDeviceRepository) GetByID(ctx context.Context, id string) (*domain.Device, error) {
	d, err := scanDevice(r.db.QueryRowContext(ctx, `SELECT `+selectColumns+` FROM devices WHERE id = ?`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, domain.ErrDeviceNotFound
	}
	return d, err
}

func (r *SQLiteDeviceRepository) ListAll(ctx context.Context) ([]*domain.Device, error) {
	return r.query(ctx, `SELECT `+selectColumns+` FROM devices ORDER BY created_at ASC, id ASC`)
}

// GetAvailableDevice returns the preferred device if online, else the most recently seen online device.
func (r *SQLiteDeviceRepository) GetAvailableDevice(ctx context.Context, preferredID string) (*domain.Device, error) {
	if preferredID != "" {
		if d, err := r.GetByID(ctx, preferredID); err == nil && d.Status == domain.DeviceStatusOnline {
			return d, nil
		}
	}
	d, err := scanDevice(r.db.QueryRowContext(ctx, `SELECT `+selectColumns+` FROM devices WHERE status = 'ONLINE'
		ORDER BY last_heartbeat DESC LIMIT 1`))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNoOnlineDevice
	}
	return d, err
}

func (r *SQLiteDeviceRepository) UpdateHeartbeat(ctx context.Context, u domain.HeartbeatUpdate) (*domain.Device, error) {
	d, err := r.GetByID(ctx, u.DeviceID)
	if err != nil {
		return nil, err
	}
	switch u.Status {
	case domain.DeviceStatusOffline, domain.DeviceStatusBusy, domain.DeviceStatusOnline:
		d.Status = u.Status
	default:
		d.Status = domain.DeviceStatusOnline
	}
	if u.BatteryLevel >= 0 {
		d.BatteryLevel = u.BatteryLevel
	}
	if u.SignalStrength != "" {
		d.SignalStrength = u.SignalStrength
	}
	if u.UptimeSec > 0 {
		d.UptimeSec = u.UptimeSec
	}
	if len(u.SimSlots) > 0 {
		d.SimSlots = u.SimSlots
		d.ActiveSimCount = 0
		for _, sim := range u.SimSlots {
			if sim.Active() && sim.CarrierName != "" {
				d.ActiveSimCount++
			}
		}
	}
	now := time.Now().UTC()
	d.LastHeartbeat, d.UpdatedAt = now, now
	_, err = r.db.ExecContext(ctx, `UPDATE devices SET status=?, battery_level=?, signal_strength=?, uptime_sec=?,
		sim_slots=?, active_sim_count=?, last_heartbeat=?, updated_at=? WHERE id=?`,
		string(d.Status), d.BatteryLevel, d.SignalStrength, d.UptimeSec, simsJSON(d.SimSlots), d.ActiveSimCount,
		now.UnixMilli(), now.UnixMilli(), d.ID)
	return d, err
}

func (r *SQLiteDeviceRepository) MarkOffline(ctx context.Context, id string) (*domain.Device, error) {
	d, err := scanDevice(r.db.QueryRowContext(ctx, `UPDATE devices SET status='OFFLINE', updated_at=? WHERE id=? RETURNING `+selectColumns,
		time.Now().UnixMilli(), id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, domain.ErrDeviceNotFound
	}
	return d, err
}

func (r *SQLiteDeviceRepository) MarkOfflineInactive(ctx context.Context, timeoutSec int64) ([]*domain.Device, error) {
	now := time.Now()
	cutoff := now.Add(-time.Duration(timeoutSec) * time.Second).UnixMilli()
	return r.query(ctx, `UPDATE devices SET status='OFFLINE', updated_at=? WHERE status='ONLINE' AND last_heartbeat < ?
		RETURNING `+selectColumns, now.UnixMilli(), cutoff)
}

// Import inserts devices that do not exist yet, as OFFLINE until they heartbeat (legacy JSON migration).
func (r *SQLiteDeviceRepository) Import(ctx context.Context, devices []*domain.Device) (int, error) {
	added := 0
	for _, d := range devices {
		if d == nil || d.ID == "" {
			continue
		}
		if _, err := r.GetByID(ctx, d.ID); err == nil {
			continue
		}
		d.Status = domain.DeviceStatusOffline
		created := d.CreatedAt
		if err := r.Upsert(ctx, d); err != nil {
			return added, err
		}
		if !created.IsZero() {
			_, _ = r.db.ExecContext(ctx, `UPDATE devices SET created_at=? WHERE id=?`, created.UnixMilli(), d.ID)
		}
		added++
	}
	return added, nil
}

func (r *SQLiteDeviceRepository) SetToken(ctx context.Context, id, tokenHash string, at time.Time) error {
	enrolled := int64(0)
	if tokenHash != "" {
		enrolled = at.UnixMilli()
	}
	res, err := r.db.ExecContext(ctx, `UPDATE devices SET token_hash=?, enrolled_at=?, updated_at=? WHERE id=?`,
		tokenHash, enrolled, at.UnixMilli(), id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return domain.ErrDeviceNotFound
	}
	return nil
}

func (r *SQLiteDeviceRepository) GetByTokenHash(ctx context.Context, tokenHash string) (*domain.Device, error) {
	if tokenHash == "" {
		return nil, domain.ErrInvalidDeviceToken
	}
	d, err := scanDevice(r.db.QueryRowContext(ctx, `SELECT `+selectColumns+` FROM devices WHERE token_hash = ?`, tokenHash))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, domain.ErrInvalidDeviceToken
	}
	return d, err
}
