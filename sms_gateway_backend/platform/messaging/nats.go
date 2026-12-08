// Package messaging runs an embedded NATS server (with JetStream) inside the
// gateway process. Nothing external is required: no nats-server binary, no Docker.
// The client connects in-process, so by default the server opens no TCP port.
package messaging

import (
	"errors"
	"fmt"
	"os"
	"time"

	"github.com/nats-io/nats-server/v2/server"
	"github.com/nats-io/nats.go"
	"github.com/nats-io/nats.go/jetstream"
	"github.com/rs/zerolog"
)

type Config struct {
	// StoreDir holds JetStream's persistent data (streams, consumer state).
	StoreDir string
	// Port > 0 also exposes the server on 127.0.0.1:Port for external NATS clients
	// (e.g. `nats` CLI for debugging). 0 keeps it in-process only.
	Port int
	// MaxStoreBytes caps JetStream disk usage (0 = 1 GiB).
	MaxStoreBytes int64
}

// Embedded is a running NATS server plus an in-process client connection.
type Embedded struct {
	Server *server.Server
	Conn   *nats.Conn
	JS     jetstream.JetStream
}

func Start(cfg Config, log zerolog.Logger) (*Embedded, error) {
	if cfg.StoreDir == "" {
		return nil, errors.New("nats: StoreDir is required")
	}
	if err := os.MkdirAll(cfg.StoreDir, 0o700); err != nil {
		return nil, fmt.Errorf("nats store dir: %w", err)
	}
	if cfg.MaxStoreBytes <= 0 {
		cfg.MaxStoreBytes = 1 << 30
	}
	opts := &server.Options{
		ServerName:         "sms-gateway-embedded",
		Host:               "127.0.0.1",
		Port:               cfg.Port,
		DontListen:         cfg.Port <= 0,
		NoSigs:             true, // the app owns signal handling
		JetStream:          true,
		StoreDir:           cfg.StoreDir,
		JetStreamMaxMemory: 64 << 20,
		JetStreamMaxStore:  cfg.MaxStoreBytes,
		MaxPayload:         1 << 20,
	}
	ns, err := server.NewServer(opts)
	if err != nil {
		return nil, fmt.Errorf("nats: new server: %w", err)
	}
	ns.SetLoggerV2(natsLogger{log.With().Str("component", "nats").Logger()}, false, false, false)
	go ns.Start()
	if !ns.ReadyForConnections(15 * time.Second) {
		ns.Shutdown()
		return nil, errors.New("nats: server not ready within 15s")
	}

	nc, err := nats.Connect("", nats.InProcessServer(ns), nats.Name("sms-gateway"), nats.MaxReconnects(-1))
	if err != nil {
		ns.Shutdown()
		return nil, fmt.Errorf("nats: connect: %w", err)
	}
	js, err := jetstream.New(nc)
	if err != nil {
		nc.Close()
		ns.Shutdown()
		return nil, fmt.Errorf("nats: jetstream: %w", err)
	}
	log.Info().Str("store", cfg.StoreDir).Int("port", cfg.Port).Bool("in_process_only", cfg.Port <= 0).Msg("embedded NATS started")
	return &Embedded{Server: ns, Conn: nc, JS: js}, nil
}

// Close drains the client (flushing pending publishes) and stops the server.
func (e *Embedded) Close() {
	if e == nil {
		return
	}
	if e.Conn != nil {
		_ = e.Conn.Drain()
		for i := 0; i < 50 && !e.Conn.IsClosed(); i++ {
			time.Sleep(20 * time.Millisecond)
		}
	}
	if e.Server != nil {
		e.Server.Shutdown()
		e.Server.WaitForShutdown()
	}
}

// natsLogger adapts the NATS server's logger interface to zerolog.
type natsLogger struct{ l zerolog.Logger }

func (n natsLogger) Noticef(format string, v ...any) { n.l.Debug().Msgf(format, v...) }
func (n natsLogger) Warnf(format string, v ...any)   { n.l.Warn().Msgf(format, v...) }
func (n natsLogger) Fatalf(format string, v ...any)  { n.l.Error().Msgf(format, v...) }
func (n natsLogger) Errorf(format string, v ...any)  { n.l.Error().Msgf(format, v...) }
func (n natsLogger) Debugf(format string, v ...any)  { n.l.Debug().Msgf(format, v...) }
func (n natsLogger) Tracef(format string, v ...any)  { n.l.Trace().Msgf(format, v...) }
