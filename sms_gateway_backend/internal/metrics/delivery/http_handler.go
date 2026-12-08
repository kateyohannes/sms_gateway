package delivery

import (
	"net/http"

	"github.com/go-chi/chi/v5"

	deviceApp "sms_gateway_backend/internal/device/application"
	deviceDomain "sms_gateway_backend/internal/device/domain"
	smsApp "sms_gateway_backend/internal/sms/application"
	"sms_gateway_backend/pkg/response"
)

type MetricsHandler struct {
	smsService    *smsApp.SmsService
	deviceService *deviceApp.DeviceService
}

func NewMetricsHandler(smsService *smsApp.SmsService, deviceService *deviceApp.DeviceService) *MetricsHandler {
	return &MetricsHandler{
		smsService:    smsService,
		deviceService: deviceService,
	}
}

func (h *MetricsHandler) RegisterRoutes(r chi.Router) {
	r.Get("/metrics", h.GetMetrics)
}

func (h *MetricsHandler) GetMetrics(w http.ResponseWriter, r *http.Request) {
	smsMetrics, err := h.smsService.GetMetrics(r.Context())
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}

	devices, _ := h.deviceService.ListAll(r.Context())
	activeDevices := 0
	activeSims := 0
	for _, d := range devices {
		if d.Status == deviceDomain.DeviceStatusOnline {
			activeDevices++
			activeSims += d.ActiveSimCount
		}
	}

	response.OK(w, "metrics retrieved", map[string]any{
		"sms": map[string]any{
			"total_processed": smsMetrics.TotalProcessed,
			"total_sent":      smsMetrics.TotalSent,
			"total_delivered": smsMetrics.TotalDelivered,
			"total_failed":    smsMetrics.TotalFailed,
			"total_queued":    smsMetrics.TotalQueued,
			"delivery_rate":   smsMetrics.DeliveryRate,
			"avg_latency_ms":  smsMetrics.AvgLatencyMs,
		},
		"devices": map[string]any{
			"total_registered": len(devices),
			"active_online":    activeDevices,
			"active_sim_slots": activeSims,
		},
	})
}
