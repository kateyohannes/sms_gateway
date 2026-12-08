package delivery

import (
	"net/http"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"

	smsApp "sms_gateway_backend/internal/sms/application"
	"sms_gateway_backend/internal/webhook/application"
	"sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/response"
)

type WebhookHandler struct {
	service *application.WebhookService
}

func NewWebhookHandler(service *application.WebhookService) *WebhookHandler {
	return &WebhookHandler{service: service}
}

// RegisterDeviceRoutes: reports from phones (device token).
func (h *WebhookHandler) RegisterDeviceRoutes(r chi.Router) {
	r.Post("/", h.Ping) // POST /v1: a phone testing its configured base URL
	r.Post("/webhooks/test", h.Ping)
	r.Post("/webhooks/mobile/status", h.StatusUpdate)
	r.Post("/webhooks/mobile/incoming", h.IncomingSms)
	r.Post("/webhooks/mobile/outbound", h.OutboundSms)
}

// RegisterAdminRoutes: reads for the dashboard (shared API key).
func (h *WebhookHandler) RegisterAdminRoutes(r chi.Router) {
	r.Get("/inbound", h.ListInbound)
}

func (h *WebhookHandler) StatusUpdate(w http.ResponseWriter, r *http.Request) {
	var in domain.StatusUpdateEvent
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}

	if err := h.service.ProcessStatusUpdate(r.Context(), in); err != nil {
		response.BadRequest(w, err.Error())
		return
	}

	response.OK(w, "status update acknowledged", map[string]any{
		"acknowledged": true,
		"message_id":   in.ID,
	})
}

func (h *WebhookHandler) IncomingSms(w http.ResponseWriter, r *http.Request) {
	var in domain.IncomingSmsEvent
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	// The authenticated device is authoritative; the header is only a fallback.
	if self, ok := httputils.DeviceID(r.Context()); ok {
		in.DeviceID = self
	} else if in.DeviceID == "" {
		in.DeviceID = strings.TrimSpace(r.Header.Get("X-Device-ID"))
	}

	if err := h.service.IngestIncomingSms(r.Context(), in); err != nil {
		response.BadRequest(w, err.Error())
		return
	}

	response.Created(w, "incoming SMS ingested", map[string]any{
		"ingested": true,
		"id":       in.ID,
	})
}

func (h *WebhookHandler) ListInbound(w http.ResponseWriter, r *http.Request) {
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	if limit <= 0 {
		limit = 50
	}

	list := h.service.ListInbound(r.Context(), limit)
	response.OK(w, "inbound messages retrieved", list)
}

func (h *WebhookHandler) OutboundSms(w http.ResponseWriter, r *http.Request) {
	var in smsApp.IngestOutboundInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}

	msg, err := h.service.SyncOutboundSms(r.Context(), in)
	if err != nil {
		response.BadRequest(w, err.Error())
		return
	}

	response.Created(w, "outbound SMS synced", msg)
}

func (h *WebhookHandler) Ping(w http.ResponseWriter, r *http.Request) {
	var in domain.PingEvent
	_ = httputils.ReadJSON(r, &in)
	h.service.RecordPing(r.Context(), in)

	response.OK(w, "webhook probe acknowledged", map[string]any{
		"acknowledged": true,
		"event":        in.Event,
		"gateway":      "SMS Gateway Backend",
	})
}
