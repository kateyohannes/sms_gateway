package adapters

import (
	"context"
	"crypto/rand"
	"database/sql"
	"errors"
	"time"

	"sms_gateway_backend/internal/device/domain"
	db "sms_gateway_backend/platform/database"
)

// SQLiteEnrollmentRepository stores one-time enrollment codes (hashed).
type SQLiteEnrollmentRepository struct{ db *sql.DB }

func NewSQLiteEnrollmentRepository(conn *sql.DB) *SQLiteEnrollmentRepository {
	return &SQLiteEnrollmentRepository{db: conn}
}

const enrollmentColumns = `id, code_hash, name, created_at, expires_at, used_at, device_id, revoked_at`

func scanEnrollment(row interface{ Scan(...any) error }) (*domain.Enrollment, error) {
	var e domain.Enrollment
	var created, expires int64
	var used, revoked sql.NullInt64
	if err := row.Scan(&e.ID, &e.CodeHash, &e.Name, &created, &expires, &used, &e.DeviceID, &revoked); err != nil {
		return nil, err
	}
	e.CreatedAt, e.ExpiresAt = db.FromMillis(created), db.FromMillis(expires)
	e.UsedAt, e.RevokedAt = db.NullMillis(used), db.NullMillis(revoked)
	return &e, nil
}

func (r *SQLiteEnrollmentRepository) Create(ctx context.Context, e *domain.Enrollment) error {
	_, err := r.db.ExecContext(ctx, `INSERT INTO enrollments (id, code_hash, name, created_at, expires_at) VALUES (?,?,?,?,?)`,
		e.ID, e.CodeHash, e.Name, e.CreatedAt.UnixMilli(), e.ExpiresAt.UnixMilli())
	return err
}

func (r *SQLiteEnrollmentRepository) List(ctx context.Context, limit int) ([]*domain.Enrollment, error) {
	if limit <= 0 || limit > 500 {
		limit = 100
	}
	rows, err := r.db.QueryContext(ctx, `SELECT `+enrollmentColumns+` FROM enrollments ORDER BY created_at DESC LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []*domain.Enrollment{}
	for rows.Next() {
		e, err := scanEnrollment(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

// Consume is a single conditional UPDATE, so two phones racing with the same
// code cannot both succeed.
func (r *SQLiteEnrollmentRepository) Consume(ctx context.Context, codeHash, deviceID string, now time.Time) (*domain.Enrollment, error) {
	e, err := scanEnrollment(r.db.QueryRowContext(ctx, `UPDATE enrollments SET used_at = ?, device_id = ?
		WHERE code_hash = ? AND used_at IS NULL AND revoked_at IS NULL AND expires_at > ?
		RETURNING `+enrollmentColumns, now.UnixMilli(), deviceID, codeHash, now.UnixMilli()))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, domain.ErrEnrollmentInvalid
	}
	return e, err
}

func (r *SQLiteEnrollmentRepository) Revoke(ctx context.Context, id string, now time.Time) error {
	res, err := r.db.ExecContext(ctx, `UPDATE enrollments SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL AND used_at IS NULL`,
		now.UnixMilli(), id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		var exists int
		_ = r.db.QueryRowContext(ctx, `SELECT COUNT(1) FROM enrollments WHERE id = ?`, id).Scan(&exists)
		if exists == 0 {
			return domain.ErrEnrollmentNotFound
		}
		return errors.New("only pending enrollments can be revoked")
	}
	return nil
}

// ServerSecret returns the named random secret, creating it on first use.
func ServerSecret(ctx context.Context, conn *sql.DB, name string, size int) ([]byte, error) {
	var v []byte
	err := conn.QueryRowContext(ctx, `SELECT value FROM server_secrets WHERE name = ?`, name).Scan(&v)
	if err == nil {
		return v, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}
	v = make([]byte, size)
	if _, err := rand.Read(v); err != nil {
		return nil, err
	}
	// INSERT OR IGNORE + re-read keeps concurrent first starts consistent.
	if _, err := conn.ExecContext(ctx, `INSERT OR IGNORE INTO server_secrets(name, value, created_at) VALUES (?,?,?)`,
		name, v, time.Now().UnixMilli()); err != nil {
		return nil, err
	}
	err = conn.QueryRowContext(ctx, `SELECT value FROM server_secrets WHERE name = ?`, name).Scan(&v)
	return v, err
}
