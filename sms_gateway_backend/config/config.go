package config

import (
	"errors"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	AppEnv         string        `json:"app_env"`
	Port           int           `json:"port"`
	APIKey         string        `json:"api_key"`
	AllowedOrigins []string      `json:"allowed_origins"`
	LogLevel       string        `json:"log_level"`
	GatewayTimeout time.Duration `json:"gateway_timeout"`
	WebhookTimeout time.Duration `json:"webhook_timeout"`
	MaxRetries     int           `json:"max_retries"`
	// InboundRetention caps how many received SMS are kept.
	InboundRetention int `json:"inbound_retention"`
	// LegacyDataFile is the old JSON snapshot; imported into SQLite once if present.
	LegacyDataFile string `json:"legacy_data_file"`
	// DBPath is the SQLite database file.
	DBPath string `json:"db_path"`
	// NatsStoreDir holds the embedded NATS JetStream data (job queue).
	NatsStoreDir string `json:"nats_store_dir"`
	// NatsPort > 0 also exposes the embedded NATS server on 127.0.0.1 for debugging tools.
	NatsPort int `json:"nats_port"`
	// DispatchWorkers / CallbackWorkers are the initial worker-pool sizes.
	DispatchWorkers int `json:"dispatch_workers"`
	CallbackWorkers int `json:"callback_workers"`
	// CallbackMaxAttempts is how many times a callback is tried before it is dead-lettered.
	CallbackMaxAttempts int `json:"callback_max_attempts"`
	// CacheTTL bounds how long cached reads may live.
	CacheTTL time.Duration `json:"cache_ttl"`
	// LogFormat is "console" (human) or "json".
	LogFormat string `json:"log_format"`
	// WebhookSigningSecret signs outgoing callbacks (HMAC); defaults to APIKey, which is never sent.
	WebhookSigningSecret string `json:"-"`
	// CallbackAllowedHosts limits per-message callback_url hosts; empty allows any public host.
	CallbackAllowedHosts []string `json:"callback_allowed_hosts"`
	// AllowPrivateCallbacks permits callbacks to loopback/LAN addresses (local testing only).
	AllowPrivateCallbacks bool `json:"allow_private_callbacks"`
}

// leakedSampleKey was published in the repo docs; it must never be accepted again.
const leakedSampleKey = "gw_sec_live_992147"

// Validate refuses to start with a missing, weak or previously published API key.
func (c Config) Validate() error {
	switch {
	case c.APIKey == "":
		return errors.New("API_KEY is required (generate one with: openssl rand -hex 24)")
	case c.APIKey == leakedSampleKey:
		return errors.New("API_KEY is the published sample key; generate a new one (openssl rand -hex 24)")
	case len(c.APIKey) < 16:
		return errors.New("API_KEY must be at least 16 characters")
	}
	return nil
}

// SigningSecret is the HMAC key for outgoing callbacks.
func (c Config) SigningSecret() string {
	if c.WebhookSigningSecret != "" {
		return c.WebhookSigningSecret
	}
	return c.APIKey
}

func Load() Config {
	return Config{
		AppEnv:              getEnv("APP_ENV", "development"),
		Port:                getEnvInt("PORT", 8090),
		APIKey:              strings.TrimSpace(os.Getenv("API_KEY")),
		AllowedOrigins:      getEnvSlice("ALLOWED_ORIGINS", nil),
		LogLevel:            getEnv("LOG_LEVEL", "info"),
		GatewayTimeout:      time.Duration(getEnvInt("GATEWAY_TIMEOUT_SEC", 10)) * time.Second,
		WebhookTimeout:      time.Duration(getEnvInt("WEBHOOK_TIMEOUT_SEC", 8)) * time.Second,
		MaxRetries:          getEnvInt("MAX_RETRIES", 3),
		InboundRetention:    getEnvInt("INBOUND_RETENTION", 10000),
		LegacyDataFile:      getEnv("DATA_FILE", "data/state.json"),
		DBPath:              getEnv("DB_PATH", "data/gateway.db"),
		NatsStoreDir:        getEnv("NATS_STORE_DIR", "data/nats"),
		NatsPort:            getEnvInt("NATS_PORT", 0),
		DispatchWorkers:     getEnvInt("DISPATCH_WORKERS", 4),
		CallbackWorkers:     getEnvInt("CALLBACK_WORKERS", 4),
		CallbackMaxAttempts: getEnvInt("CALLBACK_MAX_ATTEMPTS", 6),
		CacheTTL:            time.Duration(getEnvInt("CACHE_TTL_SEC", 30)) * time.Second,
		LogFormat:           getEnv("LOG_FORMAT", defaultLogFormat()),

		WebhookSigningSecret: strings.TrimSpace(os.Getenv("WEBHOOK_SIGNING_SECRET")),

		CallbackAllowedHosts:  getEnvSlice("CALLBACK_ALLOWED_HOSTS", nil),
		AllowPrivateCallbacks: os.Getenv("ALLOW_PRIVATE_CALLBACKS") == "true",
	}
}

func defaultLogFormat() string {
	if getEnv("APP_ENV", "development") == "development" {
		return "console"
	}
	return "json"
}

func getEnv(key, defaultVal string) string {
	if val := os.Getenv(key); val != "" {
		return val
	}
	return defaultVal
}

func getEnvInt(key string, defaultVal int) int {
	if val := os.Getenv(key); val != "" {
		if n, err := strconv.Atoi(val); err == nil {
			return n
		}
	}
	return defaultVal
}

func getEnvSlice(key string, defaultVal []string) []string {
	if val := os.Getenv(key); val != "" {
		parts := strings.Split(val, ",")
		var cleaned []string
		for _, p := range parts {
			if s := strings.TrimSpace(p); s != "" {
				cleaned = append(cleaned, s)
			}
		}
		if len(cleaned) > 0 {
			return cleaned
		}
	}
	return defaultVal
}
