package response

import (
	"time"

	"sms_gateway_backend/pkg/pagination"
)

type SuccessEnvelope struct {
	Success         bool   `json:"success"`
	Message         string `json:"message"`
	Data            any    `json:"data,omitempty"`
	Meta            *Meta  `json:"meta,omitempty"`
	ResponseMessage string `json:"response_message"`
	ResponseCode    Code   `json:"response_code"`
	Timestamp       string `json:"timestamp"`
}

type ErrorEnvelope struct {
	Success         bool   `json:"success"`
	ErrorMessage    string `json:"error_message"`
	ResponseMessage string `json:"response_message"`
	ResponseCode    Code   `json:"response_code"`
	Timestamp       string `json:"timestamp"`
}

type Meta struct {
	Pagination *pagination.Pagination `json:"pagination,omitempty"`
	Filters    map[string]string      `json:"filters,omitempty"`
}

func now() string {
	return time.Now().UTC().Format(time.RFC3339)
}
