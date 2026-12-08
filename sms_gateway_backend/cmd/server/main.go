package main

import (
	"context"
	"os"
	"os/signal"
	"syscall"

	"sms_gateway_backend/config"
	"sms_gateway_backend/internal"
	"sms_gateway_backend/platform/logger"
)

func main() {
	loadDotEnv(".env")

	cfg := config.Load()
	lg := logger.New(cfg.LogLevel, cfg.LogFormat)
	if err := cfg.Validate(); err != nil {
		lg.Fatal().Err(err).Msg("invalid configuration")
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	app, err := internal.New(cfg, lg)
	if err != nil {
		lg.Fatal().Err(err).Msg("failed to initialize application")
	}

	if err := app.Run(ctx); err != nil {
		lg.Fatal().Err(err).Msg("server error")
	}
}

func loadDotEnv(path string) {
	body, err := os.ReadFile(path)
	if err != nil {
		return
	}
	for _, line := range splitLines(string(body)) {
		if line == "" || line[0] == '#' {
			continue
		}
		key, val, ok := cut(line, "=")
		if !ok || os.Getenv(key) != "" {
			continue
		}
		_ = os.Setenv(key, val)
	}
}

func splitLines(s string) []string {
	out := []string{}
	start := 0
	for i := 0; i < len(s); i++ {
		if s[i] == '\n' {
			line := s[start:i]
			if len(line) > 0 && line[len(line)-1] == '\r' {
				line = line[:len(line)-1]
			}
			out = append(out, line)
			start = i + 1
		}
	}
	if start < len(s) {
		out = append(out, s[start:])
	}
	return out
}

func cut(s, sep string) (string, string, bool) {
	for i := 0; i+len(sep) <= len(s); i++ {
		if s[i:i+len(sep)] == sep {
			return trim(s[:i]), trim(s[i+len(sep):]), true
		}
	}
	return "", "", false
}

func trim(s string) string {
	for len(s) > 0 && (s[0] == ' ' || s[0] == '\t') {
		s = s[1:]
	}
	for len(s) > 0 && (s[len(s)-1] == ' ' || s[len(s)-1] == '\t' || s[len(s)-1] == '"') {
		s = s[:len(s)-1]
	}
	if len(s) > 0 && s[0] == '"' {
		s = s[1:]
	}
	return s
}
