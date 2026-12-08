package delivery

import (
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/internal/device/application"
	"sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/response"
)

type DeviceHandler struct {
	service *application.DeviceService
	enroll  *application.EnrollmentService
	limiter *httputils.FailureLimiter
}

func NewDeviceHandler(service *application.DeviceService, enroll *application.EnrollmentService) *DeviceHandler {
	// 10 wrong codes per IP per 15 minutes; with 60-bit codes guessing is hopeless anyway.
	return &DeviceHandler{service: service, enroll: enroll, limiter: httputils.NewFailureLimiter(10, 15*time.Minute)}
}

// RegisterAdminRoutes: dashboard / integrations (shared API key).
func (h *DeviceHandler) RegisterAdminRoutes(r chi.Router) {
	r.Get("/devices", h.ListAll)
	r.Get("/devices/enrollments", h.ListEnrollments)
	r.Post("/devices/enrollments", h.CreateEnrollment)
	r.Delete("/devices/enrollments/{id}", h.RevokeEnrollment)
	r.Get("/devices/{id}", h.GetByID)
	r.Post("/devices/{id}/offline", h.OfflineByID)
	r.Post("/devices/{id}/revoke", h.RevokeDevice)
}

// RegisterDeviceRoutes: phones, authenticated by their device token.
func (h *DeviceHandler) RegisterDeviceRoutes(r chi.Router) {
	r.Get("/devices/verify", h.Verify)
	r.Post("/devices/heartbeat", h.Heartbeat)
	r.Post("/devices/offline", h.Offline)
}

// Verify confirms the calling phone holds a valid device token. DeviceAuth has
// already rejected missing, unknown and revoked tokens with 401, so reaching
// here means the device is tokenized.
func (h *DeviceHandler) Verify(w http.ResponseWriter, r *http.Request) {
	id, _ := httputils.DeviceID(r.Context())
	dev, err := h.service.GetByID(r.Context(), id)
	if err != nil {
		if errors.Is(err, domain.ErrDeviceNotFound) {
			response.NotFound(w, err.Error())
			return
		}
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "device token is valid", map[string]any{
		"tokenized":   true,
		"device_id":   dev.ID,
		"name":        dev.Name,
		"status":      dev.Status,
		"enrolled_at": dev.EnrolledAt,
	})
}

// RegisterSharedRoutes: admin key or device token (a device may only register itself).
func (h *DeviceHandler) RegisterSharedRoutes(r chi.Router) {
	r.Post("/devices/register", h.Register)
}

// RegisterPublicRoutes: no credentials; the enrollment code is the credential.
func (h *DeviceHandler) RegisterPublicRoutes(r chi.Router) {
	r.Post("/devices/enroll", h.Enroll)
}

// ownID resolves which device a device-authenticated request may act as.
// Admin requests (no device in context) may act as any device.
func ownID(w http.ResponseWriter, r *http.Request, requested string) (string, bool) {
	self, isDevice := httputils.DeviceID(r.Context())
	if !isDevice {
		return requested, true
	}
	if requested != "" && requested != self {
		response.Forbidden(w, "a device token can only act as its own device ("+self+")")
		return "", false
	}
	return self, true
}

func (h *DeviceHandler) Register(w http.ResponseWriter, r *http.Request) {
	var in application.RegisterDeviceInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	id, ok := ownID(w, r, in.ID)
	if !ok {
		return
	}
	in.ID = id

	dev, err := h.service.Register(r.Context(), in)
	if err != nil {
		response.BadRequest(w, err.Error())
		return
	}

	response.Created(w, "device registered successfully", dev)
}

func (h *DeviceHandler) Heartbeat(w http.ResponseWriter, r *http.Request) {
	var in application.HeartbeatInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	id, ok := ownID(w, r, in.DeviceID)
	if !ok {
		return
	}
	in.DeviceID = id

	if err := h.service.Heartbeat(r.Context(), in); err != nil {
		if errors.Is(err, domain.ErrDeviceNotFound) {
			response.NotFound(w, err.Error())
			return
		}
		response.BadRequest(w, err.Error())
		return
	}

	status := string(domain.DeviceStatusOnline)
	if in.Status != "" {
		status = string(in.Status)
	}
	response.OK(w, "heartbeat received", map[string]any{
		"status": status,
	})
}

func (h *DeviceHandler) Offline(w http.ResponseWriter, r *http.Request) {
	var in application.OfflineInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	id, ok := ownID(w, r, in.DeviceID)
	if !ok {
		return
	}
	in.DeviceID = id

	dev, err := h.service.MarkOffline(r.Context(), in.DeviceID)
	if err != nil {
		if errors.Is(err, domain.ErrDeviceNotFound) {
			response.NotFound(w, err.Error())
			return
		}
		response.BadRequest(w, err.Error())
		return
	}

	response.OK(w, "device marked offline", dev)
}

func (h *DeviceHandler) OfflineByID(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	dev, err := h.service.MarkOffline(r.Context(), id)
	if err != nil {
		if errors.Is(err, domain.ErrDeviceNotFound) {
			response.NotFound(w, err.Error())
			return
		}
		response.BadRequest(w, err.Error())
		return
	}

	response.OK(w, "device marked offline", dev)
}

func (h *DeviceHandler) ListAll(w http.ResponseWriter, r *http.Request) {
	devices, err := h.service.ListAll(r.Context())
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}

	response.OK(w, "devices retrieved", devices)
}

func (h *DeviceHandler) GetByID(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if id == "" {
		response.BadRequest(w, "device id is required")
		return
	}

	dev, err := h.service.GetByID(r.Context(), id)
	if err != nil {
		response.NotFound(w, "device not found")
		return
	}

	response.OK(w, "device found", dev)
}

// ---------- enrollment ----------

type createEnrollmentInput struct {
	Name       string `json:"name"`
	TTLMinutes int    `json:"ttl_minutes"`
}

// CreateEnrollment: POST /v1/devices/enrollments {"name": "...", "ttl_minutes": 30}
// The code is returned only in this response.
func (h *DeviceHandler) CreateEnrollment(w http.ResponseWriter, r *http.Request) {
	var in createEnrollmentInput
	if r.ContentLength != 0 {
		if err := httputils.ReadJSON(r, &in); err != nil {
			response.BadRequest(w, "invalid payload: "+err.Error())
			return
		}
	}
	e, err := h.enroll.Create(r.Context(), in.Name, time.Duration(in.TTLMinutes)*time.Minute)
	if err != nil {
		response.BadRequest(w, err.Error())
		return
	}
	response.Created(w, "enrollment created; the code is shown only once", map[string]any{
		"id": e.ID, "name": e.Name, "code": e.Code, "status": e.Status,
		"created_at": e.CreatedAt, "expires_at": e.ExpiresAt,
		"enroll_path":    "/v1/devices/enroll",
		"suggested_urls": httputils.LANBaseURLs(r),
	})
}

func (h *DeviceHandler) ListEnrollments(w http.ResponseWriter, r *http.Request) {
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	list, err := h.enroll.List(r.Context(), limit)
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "enrollments retrieved", list)
}

func (h *DeviceHandler) RevokeEnrollment(w http.ResponseWriter, r *http.Request) {
	err := h.enroll.Revoke(r.Context(), chi.URLParam(r, "id"))
	switch {
	case errors.Is(err, domain.ErrEnrollmentNotFound):
		response.NotFound(w, "enrollment not found")
	case err != nil:
		response.Conflict(w, err.Error())
	default:
		response.OK(w, "enrollment revoked", map[string]any{"id": chi.URLParam(r, "id")})
	}
}

// Enroll: POST /v1/devices/enroll — called by a phone with its one-time code.
func (h *DeviceHandler) Enroll(w http.ResponseWriter, r *http.Request) {
	if h.limiter.Blocked(r) {
		response.Error(w, response.CodeTooManyRequests, "too many failed enrollment attempts; try again later")
		return
	}
	var in application.EnrollInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	res, err := h.enroll.Enroll(r.Context(), in)
	if errors.Is(err, domain.ErrEnrollmentInvalid) {
		h.limiter.Fail(r)
		response.Unauthorized(w, err.Error())
		return
	}
	if err != nil {
		response.BadRequest(w, err.Error())
		return
	}
	response.Created(w, "device enrolled; store device_token and gateway_secret securely", res)
}

// RevokeDevice: POST /v1/devices/{id}/revoke — the device's token stops working.
func (h *DeviceHandler) RevokeDevice(w http.ResponseWriter, r *http.Request) {
	dev, err := h.enroll.RevokeDevice(r.Context(), chi.URLParam(r, "id"))
	if errors.Is(err, domain.ErrDeviceNotFound) {
		response.NotFound(w, "device not found")
		return
	}
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "device access revoked; it must enroll again", dev)
}
