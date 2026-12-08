package delivery

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"

	deviceDomain "sms_gateway_backend/internal/device/domain"
	"sms_gateway_backend/internal/sms/application"
	"sms_gateway_backend/internal/sms/domain"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/pagination"
	"sms_gateway_backend/pkg/response"
)

type SmsHandler struct {
	service *application.SmsService
}

func NewSmsHandler(service *application.SmsService) *SmsHandler {
	return &SmsHandler{service: service}
}

// RegisterAdminRoutes: dashboard / integrations (shared API key).
func (h *SmsHandler) RegisterAdminRoutes(r chi.Router) {
	r.Post("/sms", h.SendSms)
	r.Post("/sms/batch", h.SendBatch)
	r.Post("/sms/{id}/retry", h.RetrySms)
}

// RegisterReadRoutes: admin or device token (the phone app shows message history).
func (h *SmsHandler) RegisterReadRoutes(r chi.Router) {
	r.Get("/sms", h.ListSms)
	r.Get("/sms/{id}", h.GetSmsByID)
}

// RegisterDeviceRoutes: phones (device token); a phone may only pull its own queue.
func (h *SmsHandler) RegisterDeviceRoutes(r chi.Router) {
	r.Post("/devices/{id}/pull", h.PullQueuedForDevice)
}

func (h *SmsHandler) SendSms(w http.ResponseWriter, r *http.Request) {
	var in application.SendSmsInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}

	msg, err := h.service.Send(r.Context(), in)
	if err != nil && msg == nil {
		response.BadRequest(w, err.Error())
		return
	}

	if msg != nil && msg.Status == domain.SmsStatusFailed {
		response.GatewayError(w, "SMS dispatch failed: "+msg.ErrorMessage)
		return
	}

	response.Created(w, "SMS accepted for dispatch", msg)
}

// SendBatch queues up to 1000 messages in one request. Invalid items are
// reported per index and do not fail the rest of the batch.
func (h *SmsHandler) SendBatch(w http.ResponseWriter, r *http.Request) {
	var in application.SendBatchInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	res, err := h.service.SendBatch(r.Context(), in)
	if err != nil {
		response.BadRequest(w, err.Error())
		return
	}
	response.Created(w, "batch accepted for dispatch", res)
}

func (h *SmsHandler) ListSms(w http.ResponseWriter, r *http.Request) {
	status := r.URL.Query().Get("status")
	recipient := r.URL.Query().Get("recipient")
	deviceID := r.URL.Query().Get("device_id")

	page, _ := strconv.Atoi(r.URL.Query().Get("page"))
	if page <= 0 {
		page = 1
	}
	perPage, _ := strconv.Atoi(r.URL.Query().Get("per_page"))
	if perPage <= 0 {
		perPage = 20
	}

	filter := domain.ListFilter{
		Status:    status,
		Recipient: recipient,
		DeviceID:  deviceID,
	}

	messages, total, err := h.service.List(r.Context(), filter, page, perPage)
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}

	pag := pagination.New(page, perPage, total)
	response.Paginated(w, "SMS messages retrieved", messages, pag)
}

func (h *SmsHandler) GetSmsByID(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if id == "" {
		response.BadRequest(w, "message id is required")
		return
	}

	msg, err := h.service.GetByID(r.Context(), id)
	if err != nil {
		response.NotFound(w, "message not found")
		return
	}

	response.OK(w, "SMS message found", msg)
}

func (h *SmsHandler) RetrySms(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	if id == "" {
		response.BadRequest(w, "message id is required")
		return
	}

	msg, err := h.service.Retry(r.Context(), id)
	if err != nil {
		switch {
		case errors.Is(err, domain.ErrSmsNotFound):
			response.NotFound(w, "message not found")
		case errors.Is(err, domain.ErrNotRetryable):
			response.Conflict(w, err.Error())
		default:
			response.BadRequest(w, err.Error())
		}
		return
	}

	response.OK(w, "SMS retry dispatched", msg)
}

func (h *SmsHandler) PullQueuedForDevice(w http.ResponseWriter, r *http.Request) {
	deviceID := chi.URLParam(r, "id")
	if deviceID == "" {
		response.BadRequest(w, "device id is required")
		return
	}
	if self, ok := httputils.DeviceID(r.Context()); ok && self != deviceID {
		response.Forbidden(w, "a device token can only pull its own queue ("+self+")")
		return
	}

	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	if limit <= 0 || limit > 50 {
		limit = 10
	}

	messages, err := h.service.PullQueuedForDevice(r.Context(), deviceID, limit)
	if err != nil {
		if errors.Is(err, deviceDomain.ErrDeviceNotFound) {
			response.NotFound(w, "device not found")
			return
		}
		response.BadRequest(w, err.Error())
		return
	}

	response.OK(w, "queued messages claimed", map[string]any{
		"device_id": deviceID,
		"count":     len(messages),
		"messages":  messages,
	})
}
