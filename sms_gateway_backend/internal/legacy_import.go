package internal

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"time"

	"github.com/rs/zerolog"

	deviceAdapters "sms_gateway_backend/internal/device/adapters"
	deviceDomain "sms_gateway_backend/internal/device/domain"
	smsAdapters "sms_gateway_backend/internal/sms/adapters"
	smsDomain "sms_gateway_backend/internal/sms/domain"
	webhookAdapters "sms_gateway_backend/internal/webhook/adapters"
	webhookDomain "sms_gateway_backend/internal/webhook/domain"
)

// legacySnapshot is the JSON file the previous in-memory store wrote every 5s.
type legacySnapshot struct {
	Sms     []*smsDomain.SmsMessage           `json:"sms"`
	Devices []*deviceDomain.Device            `json:"devices"`
	Inbound []*webhookDomain.IncomingSmsEvent `json:"inbound"`
}

// importLegacy copies a legacy JSON snapshot into SQLite once, then renames the
// file to <path>.imported-<unix> so it is never imported twice. Rows that
// already exist are skipped, so a partial earlier import can simply re-run.
// QUEUED messages are picked up by the reconciler and get dispatch jobs.
func importLegacy(ctx context.Context, path string, sms *smsAdapters.SQLiteSmsRepository, devices *deviceAdapters.SQLiteDeviceRepository, inbound *webhookAdapters.InboundStore, log zerolog.Logger) error {
	if path == "" {
		return nil
	}
	body, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("read legacy state %s: %w", path, err)
	}
	var snap legacySnapshot
	if err := json.Unmarshal(body, &snap); err != nil {
		return fmt.Errorf("parse legacy state %s: %w", path, err)
	}
	nSms, err := sms.Import(ctx, snap.Sms)
	if err != nil {
		return fmt.Errorf("import legacy sms: %w", err)
	}
	nDev, err := devices.Import(ctx, snap.Devices)
	if err != nil {
		return fmt.Errorf("import legacy devices: %w", err)
	}
	nIn, err := inbound.Import(ctx, snap.Inbound)
	if err != nil {
		return fmt.Errorf("import legacy inbound: %w", err)
	}
	done := fmt.Sprintf("%s.imported-%d", path, time.Now().Unix())
	if err := os.Rename(path, done); err != nil {
		return fmt.Errorf("rename imported legacy state: %w", err)
	}
	log.Info().Str("from", path).Str("renamed_to", done).Int("sms", nSms).Int("devices", nDev).Int("inbound", nIn).
		Msg("imported legacy JSON state into SQLite")
	return nil
}
