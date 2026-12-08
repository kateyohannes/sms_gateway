package adapters

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"time"
)

type GatewaySendRequest struct {
	MessageID   string `json:"message_id,omitempty"`
	To          string `json:"to"`
	Message     string `json:"message"`
	Sim         int    `json:"sim"`
	Priority    string `json:"priority"`
	CallbackURL string `json:"callback_url,omitempty"`
}

type GatewaySendResponse struct {
	Success   bool   `json:"success"`
	MessageID string `json:"messageId"`
	Recipient string `json:"recipient"`
	Status    string `json:"status"`
	SimUsed   string `json:"simUsed"`
	LatencyMs int64  `json:"latencyMs"`
	Timestamp string `json:"timestamp"`
	ErrorCode string `json:"errorCode,omitempty"`
	Error     string `json:"error,omitempty"`
	Message   string `json:"message,omitempty"`
}

type MobileGatewayClient struct {
	httpClient *http.Client
	apiKey     string
}

func NewMobileGatewayClient(apiKey string, timeout time.Duration) *MobileGatewayClient {
	if timeout <= 0 {
		timeout = 10 * time.Second
	}
	transport := &http.Transport{
		DialContext: (&net.Dialer{
			Timeout:   2 * time.Second,
			KeepAlive: 30 * time.Second,
		}).DialContext,
		MaxIdleConns:          32,
		IdleConnTimeout:       60 * time.Second,
		ResponseHeaderTimeout: timeout,
	}
	return &MobileGatewayClient{
		httpClient: &http.Client{
			Timeout:   timeout,
			Transport: transport,
		},
		apiKey: apiKey,
	}
}

// DispatchToDevice POSTs req to the phone at baseURL. secret is the credential the
// phone expects (its gateway secret); empty falls back to the shared API key.
func (c *MobileGatewayClient) DispatchToDevice(ctx context.Context, baseURL, secret string, req GatewaySendRequest) (*GatewaySendResponse, error) {
	if baseURL == "" {
		return nil, errors.New("empty gateway base url")
	}

	endpoint := fmt.Sprintf("%s/api/v1/sms", baseURL)
	bodyBytes, err := json.Marshal(req)
	if err != nil {
		return nil, err
	}

	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(bodyBytes))
	if err != nil {
		return nil, err
	}

	httpReq.Header.Set("Content-Type", "application/json; charset=utf-8")
	if secret == "" {
		secret = c.apiKey
	}
	if secret != "" {
		httpReq.Header.Set("X-API-Key", secret)
		httpReq.Header.Set("Authorization", "Bearer "+secret)
	}

	resp, err := c.httpClient.Do(httpReq)
	if err != nil {
		return nil, fmt.Errorf("gateway communication failed: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("failed to read response: %w", err)
	}

	var res GatewaySendResponse
	if err := json.Unmarshal(body, &res); err != nil {
		return nil, fmt.Errorf("invalid response from mobile gateway (status %d): %s", resp.StatusCode, string(body))
	}

	if resp.StatusCode >= 400 || !res.Success {
		errMsg := res.Error
		if errMsg == "" {
			errMsg = res.Message
		}
		if errMsg == "" {
			errMsg = fmt.Sprintf("gateway HTTP %d", resp.StatusCode)
		}
		return &res, fmt.Errorf("mobile gateway error: %s", errMsg)
	}

	return &res, nil
}
