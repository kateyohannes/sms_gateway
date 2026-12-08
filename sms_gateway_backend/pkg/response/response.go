package response

import (
	"net/http"

	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/pagination"
)

func WriteJSON(w http.ResponseWriter, status int, payload any) {
	httputils.WriteJSON(w, status, payload)
}

func Success(w http.ResponseWriter, code Code, message string, data any) {
	WriteJSON(w, code.HTTPStatus(), SuccessEnvelope{
		Success:         true,
		Message:         message,
		Data:            data,
		ResponseMessage: code.Message(),
		ResponseCode:    code,
		Timestamp:       now(),
	})
}

func OK(w http.ResponseWriter, message string, data any) {
	Success(w, CodeSuccess, message, data)
}

func Created(w http.ResponseWriter, message string, data any) {
	Success(w, CodeCreated, message, data)
}

func Updated(w http.ResponseWriter, message string, data any) {
	Success(w, CodeUpdated, message, data)
}

func Deleted(w http.ResponseWriter, message string) {
	Success(w, CodeDeleted, message, nil)
}

func Paginated(w http.ResponseWriter, message string, data any, pag *pagination.Pagination) {
	WriteJSON(w, http.StatusOK, SuccessEnvelope{
		Success:         true,
		Message:         message,
		Data:            data,
		Meta:            &Meta{Pagination: pag},
		ResponseMessage: CodeSuccess.Message(),
		ResponseCode:    CodeSuccess,
		Timestamp:       now(),
	})
}

func Error(w http.ResponseWriter, code Code, errMessage string) {
	WriteJSON(w, code.HTTPStatus(), ErrorEnvelope{
		Success:         false,
		ErrorMessage:    errMessage,
		ResponseMessage: code.Message(),
		ResponseCode:    code,
		Timestamp:       now(),
	})
}

func BadRequest(w http.ResponseWriter, message string) {
	Error(w, CodeBadRequest, message)
}

func ValidationError(w http.ResponseWriter, message string) {
	Error(w, CodeValidationError, message)
}

func Unauthorized(w http.ResponseWriter, message string) {
	Error(w, CodeUnauthorized, message)
}

func Forbidden(w http.ResponseWriter, message string) {
	Error(w, CodeForbidden, message)
}

func NotFound(w http.ResponseWriter, message string) {
	Error(w, CodeNotFound, message)
}

func Conflict(w http.ResponseWriter, message string) {
	Error(w, CodeConflict, message)
}

func InternalError(w http.ResponseWriter, message string) {
	if message == "" {
		message = "Internal server error"
	}
	Error(w, CodeInternalError, message)
}

func GatewayError(w http.ResponseWriter, message string) {
	Error(w, CodeGatewayError, message)
}
