package delivery

import (
	"errors"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/internal/analytics/application"
	"sms_gateway_backend/pkg/pagination"
	"sms_gateway_backend/pkg/response"
)

type AnalyticsHandler struct {
	service *application.Service
}

func NewAnalyticsHandler(service *application.Service) *AnalyticsHandler {
	return &AnalyticsHandler{service: service}
}

func (h *AnalyticsHandler) RegisterRoutes(r chi.Router) {
	r.Get("/analytics/summary", h.Summary)
	r.Get("/conversations", h.ListConversations)
	r.Get("/conversations/{number}", h.GetConversation)
}

// parseTime accepts RFC 3339 or Unix milliseconds.
func parseTime(v string) (time.Time, error) {
	v = strings.TrimSpace(v)
	if v == "" {
		return time.Time{}, nil
	}
	if ms, err := strconv.ParseInt(v, 10, 64); err == nil {
		return time.UnixMilli(ms).UTC(), nil
	}
	t, err := time.Parse(time.RFC3339, v)
	if err != nil {
		return time.Time{}, errors.New("must be RFC 3339 or Unix milliseconds")
	}
	return t.UTC(), nil
}

// Summary: GET /v1/analytics/summary?from=&to=&bucket=<sec>&tz_offset=<min east of UTC>&heatmap_days=
func (h *AnalyticsHandler) Summary(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	from, err := parseTime(q.Get("from"))
	if err != nil {
		response.BadRequest(w, "from "+err.Error())
		return
	}
	to, err := parseTime(q.Get("to"))
	if err != nil {
		response.BadRequest(w, "to "+err.Error())
		return
	}
	if !from.IsZero() && !to.IsZero() && !from.Before(to) {
		response.BadRequest(w, "from must be before to")
		return
	}
	if !from.IsZero() && !to.IsZero() && to.Sub(from) > 366*24*time.Hour {
		response.BadRequest(w, "range may not exceed 366 days")
		return
	}
	bucket, _ := strconv.Atoi(q.Get("bucket"))
	tz, _ := strconv.Atoi(q.Get("tz_offset"))
	if tz < -14*60 || tz > 14*60 {
		response.BadRequest(w, "tz_offset must be between -840 and 840 minutes")
		return
	}
	days, _ := strconv.Atoi(q.Get("heatmap_days"))

	sum, err := h.service.Summary(r.Context(), application.SummaryQuery{From: from, To: to, BucketSec: bucket, TZOffsetMin: tz, HeatmapDays: days})
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "analytics summary", sum)
}

// ListConversations: GET /v1/conversations?q=&filter=awaiting|failed&page=&per_page=
func (h *AnalyticsHandler) ListConversations(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	filter := q.Get("filter")
	if filter != "" && filter != "awaiting" && filter != "failed" {
		response.BadRequest(w, "filter must be awaiting or failed")
		return
	}
	page, _ := strconv.Atoi(q.Get("page"))
	perPage, _ := strconv.Atoi(q.Get("per_page"))
	list, err := h.service.ListConversations(r.Context(), application.ConversationQuery{Q: q.Get("q"), Filter: filter, Page: page, PerPage: perPage})
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	if page <= 0 {
		page = 1
	}
	if perPage <= 0 || perPage > 200 {
		perPage = 50
	}
	response.Paginated(w, "conversations retrieved", list, pagination.New(page, perPage, int64(list.Total)))
}

// GetConversation: GET /v1/conversations/{number}?limit=  (number may be URL-encoded, e.g. %2B251…)
func (h *AnalyticsHandler) GetConversation(w http.ResponseWriter, r *http.Request) {
	number, err := url.PathUnescape(chi.URLParam(r, "number"))
	if err != nil || strings.TrimSpace(number) == "" {
		response.BadRequest(w, "phone number is required")
		return
	}
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	th, err := h.service.GetConversation(r.Context(), number, limit)
	if errors.Is(err, application.ErrConversationNotFound) {
		response.NotFound(w, "no messages for this number")
		return
	}
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "conversation retrieved", th)
}
