package adapters

import (
	"context"
	"crypto/subtle"
	"time"

	"sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/platform/cache"
)

// CachedDeviceRepository fronts another repository with an in-memory cache.
//
// Device reads are hot (every send picks a gateway, the dashboard polls the list)
// while writes are rare (register, heartbeat every few seconds). Every write
// clears the cache, so readers never see data older than the last write; the TTL
// only bounds staleness from writes made by another process.
type CachedDeviceRepository struct {
	inner domain.Repository
	c     *cache.Cache[[]*domain.Device]
}

func NewCachedDeviceRepository(inner domain.Repository, c *cache.Cache[[]*domain.Device]) *CachedDeviceRepository {
	return &CachedDeviceRepository{inner: inner, c: c}
}

const allKey = "devices:all"

// all returns copies so callers can never mutate cached values.
func (r *CachedDeviceRepository) all(ctx context.Context) ([]*domain.Device, error) {
	list, err := r.c.GetOrLoad(allKey, func() ([]*domain.Device, error) { return r.inner.ListAll(ctx) })
	if err != nil {
		return nil, err
	}
	out := make([]*domain.Device, len(list))
	for i, d := range list {
		c := *d
		c.SimSlots = append([]domain.SimInfo(nil), d.SimSlots...)
		out[i] = &c
	}
	return out, nil
}

func (r *CachedDeviceRepository) ListAll(ctx context.Context) ([]*domain.Device, error) {
	return r.all(ctx)
}

func (r *CachedDeviceRepository) GetByID(ctx context.Context, id string) (*domain.Device, error) {
	list, err := r.all(ctx)
	if err != nil {
		return nil, err
	}
	for _, d := range list {
		if d.ID == id {
			return d, nil
		}
	}
	return nil, domain.ErrDeviceNotFound
}

func (r *CachedDeviceRepository) GetAvailableDevice(ctx context.Context, preferredID string) (*domain.Device, error) {
	list, err := r.all(ctx)
	if err != nil {
		return nil, err
	}
	var best *domain.Device
	for _, d := range list {
		if d.Status != domain.DeviceStatusOnline {
			continue
		}
		if d.ID == preferredID {
			return d, nil
		}
		if best == nil || d.LastHeartbeat.After(best.LastHeartbeat) {
			best = d
		}
	}
	if best == nil {
		return nil, ErrNoOnlineDevice
	}
	return best, nil
}

func (r *CachedDeviceRepository) Upsert(ctx context.Context, d *domain.Device) error {
	defer r.c.Delete(allKey)
	return r.inner.Upsert(ctx, d)
}

func (r *CachedDeviceRepository) UpdateHeartbeat(ctx context.Context, u domain.HeartbeatUpdate) (*domain.Device, error) {
	defer r.c.Delete(allKey)
	return r.inner.UpdateHeartbeat(ctx, u)
}

func (r *CachedDeviceRepository) MarkOffline(ctx context.Context, id string) (*domain.Device, error) {
	defer r.c.Delete(allKey)
	return r.inner.MarkOffline(ctx, id)
}

func (r *CachedDeviceRepository) MarkOfflineInactive(ctx context.Context, timeoutSec int64) ([]*domain.Device, error) {
	list, err := r.inner.MarkOfflineInactive(ctx, timeoutSec)
	if len(list) > 0 {
		r.c.Delete(allKey)
	}
	return list, err
}

func (r *CachedDeviceRepository) SetToken(ctx context.Context, id, tokenHash string, at time.Time) error {
	defer r.c.Delete(allKey)
	return r.inner.SetToken(ctx, id, tokenHash, at)
}

// GetByTokenHash authenticates device requests on every call, so it is served from
// the cached device list (a revoke clears the cache immediately).
func (r *CachedDeviceRepository) GetByTokenHash(ctx context.Context, tokenHash string) (*domain.Device, error) {
	if tokenHash == "" {
		return nil, domain.ErrInvalidDeviceToken
	}
	list, err := r.all(ctx)
	if err != nil {
		return nil, err
	}
	for _, d := range list {
		if d.TokenHash != "" && subtle.ConstantTimeCompare([]byte(d.TokenHash), []byte(tokenHash)) == 1 {
			return d, nil
		}
	}
	return nil, domain.ErrInvalidDeviceToken
}
