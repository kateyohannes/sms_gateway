package domain

import (
	"context"
	"errors"
	"time"
)

var ErrDeviceNotFound = errors.New("device not found")

type HeartbeatUpdate struct {
	DeviceID       string
	BatteryLevel   int
	SignalStrength string
	UptimeSec      int64
	Status         DeviceStatus
	SimSlots       []SimInfo
}

type Repository interface {
	Upsert(ctx context.Context, device *Device) error
	GetByID(ctx context.Context, id string) (*Device, error)
	ListAll(ctx context.Context) ([]*Device, error)
	GetAvailableDevice(ctx context.Context, preferredID string) (*Device, error)
	UpdateHeartbeat(ctx context.Context, update HeartbeatUpdate) (*Device, error)
	MarkOffline(ctx context.Context, id string) (*Device, error)
	MarkOfflineInactive(ctx context.Context, timeoutSec int64) ([]*Device, error)
	// SetToken stores the hash of a device's token ("" revokes it).
	SetToken(ctx context.Context, id, tokenHash string, at time.Time) error
	// GetByTokenHash finds the device holding a token.
	GetByTokenHash(ctx context.Context, tokenHash string) (*Device, error)
}

// ---------- enrollment ----------

var (
	ErrEnrollmentNotFound = errors.New("enrollment not found")
	// ErrEnrollmentInvalid is deliberately vague: unknown, expired, used and
	// revoked codes are indistinguishable to the caller.
	ErrEnrollmentInvalid  = errors.New("enrollment code is invalid or expired")
	ErrInvalidDeviceToken = errors.New("invalid or revoked device token")
)

type EnrollmentStatus string

const (
	EnrollmentPending EnrollmentStatus = "PENDING"
	EnrollmentUsed    EnrollmentStatus = "USED"
	EnrollmentExpired EnrollmentStatus = "EXPIRED"
	EnrollmentRevoked EnrollmentStatus = "REVOKED"
)

// Enrollment is a one-time code that lets one phone register and obtain a device token.
type Enrollment struct {
	ID        string           `json:"id"`
	Name      string           `json:"name"`
	CreatedAt time.Time        `json:"created_at"`
	ExpiresAt time.Time        `json:"expires_at"`
	UsedAt    *time.Time       `json:"used_at,omitempty"`
	DeviceID  string           `json:"device_id,omitempty"`
	RevokedAt *time.Time       `json:"revoked_at,omitempty"`
	Status    EnrollmentStatus `json:"status"`
	CodeHash  string           `json:"-"`
}

// StatusAt derives the status at time now.
func (e *Enrollment) StatusAt(now time.Time) EnrollmentStatus {
	switch {
	case e.RevokedAt != nil:
		return EnrollmentRevoked
	case e.UsedAt != nil:
		return EnrollmentUsed
	case !now.Before(e.ExpiresAt):
		return EnrollmentExpired
	default:
		return EnrollmentPending
	}
}

type EnrollmentRepository interface {
	Create(ctx context.Context, e *Enrollment) error
	List(ctx context.Context, limit int) ([]*Enrollment, error)
	// Consume atomically marks a pending, unexpired code as used by deviceID.
	Consume(ctx context.Context, codeHash, deviceID string, now time.Time) (*Enrollment, error)
	Revoke(ctx context.Context, id string, now time.Time) error
}
