package delivery

import (
	"errors"
	"net/http"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/internal/device/application"
	"sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/response"
)

type DeviceHandler struct {
	service *application.DeviceService
}

func NewDeviceHandler(service *application.DeviceService) *DeviceHandler {
	return &DeviceHandler{service: service}
}

func (h *DeviceHandler) RegisterRoutes(r chi.Router) {
	r.Post("/devices/register", h.Register)
	r.Post("/devices/heartbeat", h.Heartbeat)
	r.Post("/devices/offline", h.Offline)
	r.Post("/devices/{id}/offline", h.OfflineByID)
	r.Get("/devices", h.ListAll)
	r.Get("/devices/{id}", h.GetByID)
}

func (h *DeviceHandler) Register(w http.ResponseWriter, r *http.Request) {
	var in application.RegisterDeviceInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}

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
