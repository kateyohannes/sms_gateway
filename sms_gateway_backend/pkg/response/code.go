package response

import "net/http"

type Code string

const (
	CodeSuccess         Code = "SUCCESS"
	CodeCreated         Code = "CREATED"
	CodeUpdated         Code = "UPDATED"
	CodeDeleted         Code = "DELETED"
	CodeBadRequest      Code = "BAD_REQUEST"
	CodeUnauthorized    Code = "UNAUTHORIZED"
	CodeForbidden       Code = "FORBIDDEN"
	CodeNotFound        Code = "NOT_FOUND"
	CodeConflict        Code = "CONFLICT"
	CodeValidationError Code = "VALIDATION_ERROR"
	CodeTooManyRequests Code = "TOO_MANY_REQUESTS"
	CodeInternalError   Code = "INTERNAL_ERROR"
	CodeServiceUnavail  Code = "SERVICE_UNAVAILABLE"
	CodeTimeout         Code = "TIMEOUT"
	CodeGatewayError    Code = "GATEWAY_ERROR"
)

func (c Code) HTTPStatus() int {
	switch c {
	case CodeSuccess, CodeUpdated:
		return http.StatusOK
	case CodeCreated:
		return http.StatusCreated
	case CodeDeleted:
		return http.StatusOK
	case CodeBadRequest, CodeValidationError:
		return http.StatusBadRequest
	case CodeUnauthorized:
		return http.StatusUnauthorized
	case CodeForbidden:
		return http.StatusForbidden
	case CodeNotFound:
		return http.StatusNotFound
	case CodeConflict:
		return http.StatusConflict
	case CodeTooManyRequests:
		return http.StatusTooManyRequests
	case CodeServiceUnavail:
		return http.StatusServiceUnavailable
	case CodeTimeout:
		return http.StatusGatewayTimeout
	case CodeGatewayError:
		return http.StatusBadGateway
	default:
		return http.StatusInternalServerError
	}
}

func (c Code) Message() string {
	switch c {
	case CodeSuccess:
		return "Operation completed successfully"
	case CodeCreated:
		return "Resource created successfully"
	case CodeUpdated:
		return "Resource updated successfully"
	case CodeDeleted:
		return "Resource deleted successfully"
	case CodeBadRequest:
		return "Invalid request parameters"
	case CodeValidationError:
		return "Request validation failed"
	case CodeUnauthorized:
		return "Authentication required"
	case CodeForbidden:
		return "Access denied"
	case CodeNotFound:
		return "Resource not found"
	case CodeConflict:
		return "Resource conflict"
	case CodeInternalError:
		return "Internal server error"
	case CodeGatewayError:
		return "Gateway communication error"
	default:
		return string(c)
	}
}
