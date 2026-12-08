package delivery

import (
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/pkg/eventbus"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/response"
	"sms_gateway_backend/pkg/sse"
)

type EventsHandler struct {
	hub *sse.Hub
	pub eventbus.Publisher
}

// NewEventsHandler serves the SSE stream from hub; custom broadcasts go out on pub
// (the NATS bus) so every subscriber sees them, or straight to the hub if pub is nil.
func NewEventsHandler(hub *sse.Hub, pub eventbus.Publisher) *EventsHandler {
	if pub == nil {
		pub = eventbus.Direct{Hub: hub}
	}
	return &EventsHandler{hub: hub, pub: pub}
}

func (h *EventsHandler) RegisterRoutes(r chi.Router) {
	r.Get("/events/stream", h.StreamEvents)
	r.Get("/activities", h.ListRecentActivities)
	r.Post("/events/broadcast", h.BroadcastCustomEvent)
}

func (h *EventsHandler) StreamEvents(w http.ResponseWriter, r *http.Request) {
	h.hub.ServeHTTP(w, r)
}

func (h *EventsHandler) ListRecentActivities(w http.ResponseWriter, r *http.Request) {
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	if limit <= 0 {
		limit = 50
	}

	activities := h.hub.GetRecentActivities(limit)
	response.OK(w, "recent activities retrieved", map[string]any{
		"total":          len(activities),
		"active_streams": h.hub.ActiveClientsCount(),
		"activities":     activities,
	})
}

type BroadcastInput struct {
	Type  string `json:"type"`
	Topic string `json:"topic"`
	Data  any    `json:"data"`
}

func (h *EventsHandler) BroadcastCustomEvent(w http.ResponseWriter, r *http.Request) {
	var in BroadcastInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}

	if in.Type == "" {
		in.Type = "custom.alert"
	}
	if in.Topic == "" {
		in.Topic = "all"
	}

	h.pub.Publish(in.Type, in.Topic, in.Data)
	response.OK(w, "event broadcasted to active streams", map[string]any{
		"broadcasted":    true,
		"active_streams": h.hub.ActiveClientsCount(),
	})
}
