package domain

import (
	"context"
	"errors"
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
}
