package application

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/pkg/eventbus"
)

// Device enrollment
//
//   1. An admin creates an enrollment: a one-time code (e.g. K7QM-2XRD-9PWA) that
//      expires. Only its sha256 is stored; the code is shown once.
//   2. The phone POSTs the code with its details to /v1/devices/enroll. The code is
//      consumed atomically and the phone receives:
//        device_token   — phone → backend credential (only its sha256 is stored;
//                         revocable per device). Device endpoints require it.
//        gateway_secret — backend → phone credential, derived as
//                         HMAC(server key, device id) so it is never stored.
//   3. Revoking a device clears its token; it must enroll again.

const (
	DeviceTokenPrefix  = "gwd_"
	MaxEnrollmentTTL   = 7 * 24 * time.Hour
	DefaultEnrollment  = 30 * time.Minute
	codeAlphabet       = "0123456789ABCDEFGHJKMNPQRSTVWXYZ" // Crockford base32: no I, L, O, U
	codeGroups, codeGr = 3, 4                               // XXXX-XXXX-XXXX = 60 bits
)

type EnrollmentService struct {
	devices  domain.Repository
	enroll   domain.EnrollmentRepository
	devSvc   *DeviceService
	events   eventbus.Publisher
	gwKey    []byte // derives per-device gateway secrets
	fallback string // shared key used for devices registered before enrollment existed
	now      func() time.Time
}

func NewEnrollmentService(devices domain.Repository, enroll domain.EnrollmentRepository, devSvc *DeviceService, events eventbus.Publisher, gatewayKey []byte, fallbackKey string) *EnrollmentService {
	return &EnrollmentService{devices: devices, enroll: enroll, devSvc: devSvc, events: events, gwKey: gatewayKey, fallback: fallbackKey, now: time.Now}
}

// CreatedEnrollment is returned once, with the plaintext code.
type CreatedEnrollment struct {
	*domain.Enrollment
	Code string `json:"code"`
}

func (s *EnrollmentService) Create(ctx context.Context, name string, ttl time.Duration) (*CreatedEnrollment, error) {
	if ttl <= 0 {
		ttl = DefaultEnrollment
	}
	if ttl < time.Minute || ttl > MaxEnrollmentTTL {
		return nil, fmt.Errorf("ttl must be between 1 minute and %s", MaxEnrollmentTTL)
	}
	code, err := newCode()
	if err != nil {
		return nil, err
	}
	now := s.now().UTC()
	e := &domain.Enrollment{
		ID:        "enr_" + randHex(8),
		Name:      strings.TrimSpace(name),
		CreatedAt: now,
		ExpiresAt: now.Add(ttl),
		CodeHash:  hash(normalizeCode(code)),
	}
	if err := s.enroll.Create(ctx, e); err != nil {
		return nil, err
	}
	e.Status = domain.EnrollmentPending
	s.publish("enrollment.created", e)
	return &CreatedEnrollment{Enrollment: e, Code: code}, nil
}

func (s *EnrollmentService) List(ctx context.Context, limit int) ([]*domain.Enrollment, error) {
	list, err := s.enroll.List(ctx, limit)
	now := s.now()
	for _, e := range list {
		e.Status = e.StatusAt(now)
	}
	return list, err
}

func (s *EnrollmentService) Revoke(ctx context.Context, id string) error {
	return s.enroll.Revoke(ctx, id, s.now().UTC())
}

// EnrollInput is what a phone sends with its code.
type EnrollInput struct {
	Code string `json:"code"`
	RegisterDeviceInput
}

// EnrollResult carries the phone's new credentials (shown once).
type EnrollResult struct {
	Device        *domain.Device `json:"device"`
	DeviceToken   string         `json:"device_token"`
	GatewaySecret string         `json:"gateway_secret"`
}

func (s *EnrollmentService) Enroll(ctx context.Context, in EnrollInput) (*EnrollResult, error) {
	code := normalizeCode(in.Code)
	if len(code) != codeGroups*codeGr {
		return nil, domain.ErrEnrollmentInvalid
	}
	id := strings.TrimSpace(in.ID)
	if id == "" {
		id = "dev_" + randHex(6)
	}
	if len(id) > 64 || strings.ContainsAny(id, "/?# ") {
		return nil, errors.New("device id must be at most 64 characters without spaces or / ? #")
	}
	now := s.now().UTC()
	e, err := s.enroll.Consume(ctx, hash(code), id, now)
	if err != nil {
		return nil, err
	}
	in.ID = id
	if in.Name == "" && e.Name != "" {
		in.Name = e.Name
	}
	dev, err := s.devSvc.Register(ctx, in.RegisterDeviceInput)
	if err != nil {
		return nil, err
	}
	token := DeviceTokenPrefix + randB64(32)
	if err := s.devices.SetToken(ctx, id, hash(token), now); err != nil {
		return nil, err
	}
	dev.Enrolled, dev.EnrolledAt = true, &now
	s.publish("device.enrolled", map[string]any{"id": dev.ID, "name": dev.Name, "enrollment_id": e.ID})
	return &EnrollResult{Device: dev, DeviceToken: token, GatewaySecret: s.GatewaySecret(id)}, nil
}

// Authenticate resolves a device token to its device.
func (s *EnrollmentService) Authenticate(ctx context.Context, token string) (*domain.Device, error) {
	if !strings.HasPrefix(token, DeviceTokenPrefix) {
		return nil, domain.ErrInvalidDeviceToken
	}
	return s.devices.GetByTokenHash(ctx, hash(token))
}

// RevokeDevice invalidates a device's token and marks it offline.
func (s *EnrollmentService) RevokeDevice(ctx context.Context, id string) (*domain.Device, error) {
	if err := s.devices.SetToken(ctx, id, "", s.now().UTC()); err != nil {
		return nil, err
	}
	dev, err := s.devSvc.MarkOffline(ctx, id)
	if err != nil {
		return nil, err
	}
	s.publish("device.revoked", map[string]any{"id": id, "name": dev.Name})
	return dev, nil
}

// GatewaySecret is the credential the backend presents when it calls a phone.
func (s *EnrollmentService) GatewaySecret(deviceID string) string {
	m := hmac.New(sha256.New, s.gwKey)
	m.Write([]byte("gateway-secret:v1:" + deviceID))
	return "gws_" + base64.RawURLEncoding.EncodeToString(m.Sum(nil))
}

// SecretForDevice picks the credential for dispatching to a device: its derived
// gateway secret when enrolled, the shared key for legacy registrations.
func (s *EnrollmentService) SecretForDevice(ctx context.Context, deviceID string) string {
	if d, err := s.devices.GetByID(ctx, deviceID); err == nil && d.Enrolled {
		return s.GatewaySecret(deviceID)
	}
	return s.fallback
}

func (s *EnrollmentService) publish(t string, data any) {
	if s.events != nil {
		s.events.Publish(t, "devices", data)
	}
}

// ---------- helpers ----------

func hash(s string) string {
	sum := sha256.Sum256([]byte(s))
	return hex.EncodeToString(sum[:])
}

func newCode() (string, error) {
	b := make([]byte, codeGroups*codeGr)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	var sb strings.Builder
	for i, v := range b {
		if i > 0 && i%codeGr == 0 {
			sb.WriteByte('-')
		}
		sb.WriteByte(codeAlphabet[int(v)%len(codeAlphabet)]) // 256 % 32 == 0: unbiased
	}
	return sb.String(), nil
}

// normalizeCode accepts lower case, spaces/dashes, and the usual look-alikes (O→0, I/L→1).
func normalizeCode(c string) string {
	c = strings.ToUpper(c)
	var sb strings.Builder
	for _, r := range c {
		switch r {
		case '-', ' ', '\t':
			continue
		case 'O':
			r = '0'
		case 'I', 'L':
			r = '1'
		}
		sb.WriteRune(r)
	}
	return sb.String()
}

func randHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func randB64(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}
