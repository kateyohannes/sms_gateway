package application

import (
	"context"
	"errors"
	"time"

	"sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/pkg/eventbus"
)

type RegisterDeviceInput struct {
	ID             string           `json:"id"`
	Name           string           `json:"name"`
	IPAddress      string           `json:"ip_address"`
	Port           int              `json:"port"`
	BatteryLevel   int              `json:"battery_level"`
	SignalStrength string           `json:"signal_strength"`
	SimSlots       []domain.SimInfo `json:"sim_slots"`
}

type HeartbeatInput struct {
	DeviceID       string              `json:"device_id"`
	BatteryLevel   int                 `json:"battery_level"`
	SignalStrength string              `json:"signal_strength"`
	UptimeSec      int64               `json:"uptime_sec"`
	Status         domain.DeviceStatus `json:"status,omitempty"`
	SimSlots       []domain.SimInfo    `json:"sim_slots,omitempty"`
}

type OfflineInput struct {
	DeviceID string `json:"device_id"`
}

type DeviceService struct {
	repo   domain.Repository
	events eventbus.Publisher
}

func NewDeviceService(repo domain.Repository, events eventbus.Publisher) *DeviceService {
	return &DeviceService{
		repo:   repo,
		events: events,
	}
}

func (s *DeviceService) Register(ctx context.Context, in RegisterDeviceInput) (*domain.Device, error) {
	if in.ID == "" {
		return nil, errors.New("device id is required")
	}
	if in.IPAddress == "" {
		in.IPAddress = "127.0.0.1"
	}
	if in.Port <= 0 {
		in.Port = 8080
	}
	if in.Name == "" {
		in.Name = "SMS Gateway Device " + in.ID
	}

	activeSims := 0
	for _, sim := range in.SimSlots {
		if sim.Active() && sim.CarrierName != "" {
			activeSims++
		}
	}
	if activeSims == 0 && len(in.SimSlots) == 0 {
		activeSims = 1
	}

	dev := &domain.Device{
		ID:             in.ID,
		Name:           in.Name,
		IPAddress:      in.IPAddress,
		Port:           in.Port,
		Status:         domain.DeviceStatusOnline,
		BatteryLevel:   in.BatteryLevel,
		SignalStrength: in.SignalStrength,
		SimSlots:       in.SimSlots,
		ActiveSimCount: activeSims,
		LastHeartbeat:  time.Now().UTC(),
	}

	if err := s.repo.Upsert(ctx, dev); err != nil {
		return nil, err
	}

	if s.events != nil {
		s.events.Publish("device.registered", "devices", dev)
	}

	return dev, nil
}

func (s *DeviceService) Heartbeat(ctx context.Context, in HeartbeatInput) error {
	if in.DeviceID == "" {
		return errors.New("device_id is required")
	}
	dev, err := s.repo.UpdateHeartbeat(ctx, domain.HeartbeatUpdate{
		DeviceID:       in.DeviceID,
		BatteryLevel:   in.BatteryLevel,
		SignalStrength: in.SignalStrength,
		UptimeSec:      in.UptimeSec,
		Status:         in.Status,
		SimSlots:       in.SimSlots,
	})
	if err == nil && s.events != nil {
		s.events.Publish("device.heartbeat", "devices", dev)
	}
	return err
}

func (s *DeviceService) MarkOffline(ctx context.Context, id string) (*domain.Device, error) {
	if id == "" {
		return nil, errors.New("device_id is required")
	}
	dev, err := s.repo.MarkOffline(ctx, id)
	if err == nil && s.events != nil {
		s.events.Publish("device.offline", "devices", dev)
	}
	return dev, err
}

func (s *DeviceService) StartOfflineMonitor(ctx context.Context, interval, staleTimeout time.Duration) {
	if interval <= 0 {
		interval = 30 * time.Second
	}
	if staleTimeout <= 0 {
		staleTimeout = 90 * time.Second
	}
	ticker := time.NewTicker(interval)
	go func() {
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				offlined, err := s.repo.MarkOfflineInactive(ctx, int64(staleTimeout.Seconds()))
				if err == nil && s.events != nil {
					for _, dev := range offlined {
						s.events.Publish("device.offline", "devices", dev)
					}
				}
			}
		}
	}()
}

func (s *DeviceService) GetByID(ctx context.Context, id string) (*domain.Device, error) {
	return s.repo.GetByID(ctx, id)
}

func (s *DeviceService) ListAll(ctx context.Context) ([]*domain.Device, error) {
	return s.repo.ListAll(ctx)
}

func (s *DeviceService) GetAvailableGateway(ctx context.Context, preferredID string) (*domain.Device, error) {
	return s.repo.GetAvailableDevice(ctx, preferredID)
}
