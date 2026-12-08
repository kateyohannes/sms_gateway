// Package delivery exposes queue management over HTTP.
package delivery

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"

	"sms_gateway_backend/internal/queue"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/response"
)

type QueueHandler struct {
	m      *queue.Manager
	system func(r *http.Request) any
}

// NewQueueHandler; system (optional) supplies extra runtime info for GET /v1/system.
func NewQueueHandler(m *queue.Manager, system func(r *http.Request) any) *QueueHandler {
	return &QueueHandler{m: m, system: system}
}

func (h *QueueHandler) RegisterRoutes(r chi.Router) {
	r.Get("/queues", h.List)
	r.Get("/queues/dead", h.ListDead)
	r.Post("/queues/dead/{id}/retry", h.RetryDead)
	r.Delete("/queues/dead/{id}", h.DeleteDead)
	r.Get("/queues/{name}", h.Get)
	r.Patch("/queues/{name}", h.Update)
	r.Post("/queues/{name}/pause", h.pauseFn(true))
	r.Post("/queues/{name}/resume", h.pauseFn(false))
	if h.system != nil {
		r.Get("/system", func(w http.ResponseWriter, r *http.Request) { response.OK(w, "system status", h.system(r)) })
	}
}

func (h *QueueHandler) List(w http.ResponseWriter, r *http.Request) {
	stats, err := h.m.Stats(r.Context())
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "queues retrieved", stats)
}

func (h *QueueHandler) Get(w http.ResponseWriter, r *http.Request) {
	// Update with no changes returns current stats.
	s, err := h.m.Update(r.Context(), chi.URLParam(r, "name"), nil, nil)
	h.reply(w, s, err)
}

type updateInput struct {
	Paused      *bool `json:"paused"`
	Concurrency *int  `json:"concurrency"`
}

// Update: PATCH /v1/queues/{name} {"paused": true, "concurrency": 8}
func (h *QueueHandler) Update(w http.ResponseWriter, r *http.Request) {
	var in updateInput
	if err := httputils.ReadJSON(r, &in); err != nil {
		response.BadRequest(w, "invalid payload: "+err.Error())
		return
	}
	s, err := h.m.Update(r.Context(), chi.URLParam(r, "name"), in.Paused, in.Concurrency)
	h.reply(w, s, err)
}

func (h *QueueHandler) pauseFn(paused bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		s, err := h.m.Update(r.Context(), chi.URLParam(r, "name"), &paused, nil)
		h.reply(w, s, err)
	}
}

func (h *QueueHandler) reply(w http.ResponseWriter, s queue.Stats, err error) {
	switch {
	case errors.Is(err, queue.ErrUnknownQueue):
		response.NotFound(w, "queue not found")
	case err != nil:
		response.BadRequest(w, err.Error())
	default:
		response.OK(w, "queue", s)
	}
}

// ListDead: GET /v1/queues/dead?queue=sms_dispatch&limit=100
func (h *QueueHandler) ListDead(w http.ResponseWriter, r *http.Request) {
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	list, err := h.m.Dead().List(r.Context(), r.URL.Query().Get("queue"), limit)
	if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.OK(w, "dead letters retrieved", list)
}

func deadID(r *http.Request) (int64, bool) {
	id, err := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	return id, err == nil && id > 0
}

func (h *QueueHandler) RetryDead(w http.ResponseWriter, r *http.Request) {
	id, ok := deadID(r)
	if !ok {
		response.BadRequest(w, "invalid dead letter id")
		return
	}
	jobID, err := h.m.RetryDead(r.Context(), id)
	switch {
	case errors.Is(err, queue.ErrDeadNotFound):
		response.NotFound(w, "dead letter not found")
	case err != nil:
		response.BadRequest(w, err.Error())
	default:
		response.OK(w, "dead letter re-enqueued", map[string]any{"job_id": jobID})
	}
}

func (h *QueueHandler) DeleteDead(w http.ResponseWriter, r *http.Request) {
	id, ok := deadID(r)
	if !ok {
		response.BadRequest(w, "invalid dead letter id")
		return
	}
	if err := h.m.Dead().Delete(r.Context(), id); errors.Is(err, queue.ErrDeadNotFound) {
		response.NotFound(w, "dead letter not found")
		return
	} else if err != nil {
		response.InternalError(w, err.Error())
		return
	}
	response.Deleted(w, "dead letter deleted")
}
