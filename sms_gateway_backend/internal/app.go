package internal

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/http"
	"os"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/nats-io/nats.go"
	"github.com/rs/zerolog"

	"sms_gateway_backend/config"
	analyticsApp "sms_gateway_backend/internal/analytics/application"
	analyticsDelivery "sms_gateway_backend/internal/analytics/delivery"
	deviceAdapters "sms_gateway_backend/internal/device/adapters"
	deviceApp "sms_gateway_backend/internal/device/application"
	deviceDelivery "sms_gateway_backend/internal/device/delivery"
	deviceDomain "sms_gateway_backend/internal/device/domain"
	eventsDelivery "sms_gateway_backend/internal/events/delivery"
	metricsDelivery "sms_gateway_backend/internal/metrics/delivery"
	"sms_gateway_backend/internal/queue"
	queueDelivery "sms_gateway_backend/internal/queue/delivery"
	smsAdapters "sms_gateway_backend/internal/sms/adapters"
	smsApp "sms_gateway_backend/internal/sms/application"
	smsDelivery "sms_gateway_backend/internal/sms/delivery"
	webhookAdapters "sms_gateway_backend/internal/webhook/adapters"
	webhookApp "sms_gateway_backend/internal/webhook/application"
	webhookDelivery "sms_gateway_backend/internal/webhook/delivery"
	"sms_gateway_backend/pkg/callback"
	"sms_gateway_backend/pkg/eventbus"
	"sms_gateway_backend/pkg/httputils"
	"sms_gateway_backend/pkg/sse"
	"sms_gateway_backend/platform/cache"
	"sms_gateway_backend/platform/database"
	"sms_gateway_backend/platform/messaging"
)

// App wires the gateway:
//
//	SQLite (modernc, pure Go)      durable data: messages, devices, inbound SMS, dead letters
//	in-memory cache                hot reads: device list, analytics, conversation summaries
//	embedded NATS                  internal event bus → SSE bridge
//	embedded NATS JetStream        persistent job queue (sms_dispatch, callback_deliver)
//	zerolog                        structured logging
//
// Everything runs inside this one binary; no external services are needed.
type App struct {
	cfg            config.Config
	log            zerolog.Logger
	db             *sql.DB
	nats           *messaging.Embedded
	bridge         *nats.Subscription
	hub            *sse.Hub
	queue          *queue.Manager
	router         *chi.Mux
	server         *http.Server
	smsService     *smsApp.SmsService
	deviceService  *deviceApp.DeviceService
	enrollment     *deviceApp.EnrollmentService
	webhookService *webhookApp.WebhookService
	startedAt      time.Time
	stopBg         context.CancelFunc
}

func New(cfg config.Config, log zerolog.Logger) (a *App, err error) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	a = &App{cfg: cfg, log: log, startedAt: time.Now()}
	defer func() {
		if err != nil {
			a.Close()
		}
	}()

	// 1. Storage, messaging, realtime
	if a.db, err = database.Open(ctx, cfg.DBPath); err != nil {
		return nil, err
	}
	if a.nats, err = messaging.Start(messaging.Config{StoreDir: cfg.NatsStoreDir, Port: cfg.NatsPort}, log); err != nil {
		return nil, err
	}
	a.hub = sse.NewHub(200)
	if a.bridge, err = eventbus.BridgeToSSE(a.nats.Conn, a.hub); err != nil {
		return nil, fmt.Errorf("event bridge: %w", err)
	}
	bus := eventbus.NewNATS(a.nats.Conn, log)

	// 2. Repositories (SQLite) with caches in front of hot reads
	deviceCache := cache.New[[]*deviceDomain.Device](8, cfg.CacheTTL)
	deviceRepo := deviceAdapters.NewCachedDeviceRepository(deviceAdapters.NewSQLiteDeviceRepository(a.db), deviceCache)
	smsRepo := smsAdapters.NewSQLiteSmsRepository(a.db)
	inbound := webhookAdapters.NewInboundStore(a.db, cfg.InboundRetention)
	gatewayClient := smsAdapters.NewMobileGatewayClient(cfg.APIKey, cfg.GatewayTimeout)

	// 3. Services
	a.deviceService = deviceApp.NewDeviceService(deviceRepo, bus)
	gatewayKey, err := deviceAdapters.ServerSecret(ctx, a.db, "gateway_secret_key", 32)
	if err != nil {
		return nil, fmt.Errorf("gateway secret key: %w", err)
	}
	a.enrollment = deviceApp.NewEnrollmentService(deviceRepo, deviceAdapters.NewSQLiteEnrollmentRepository(a.db), a.deviceService, bus, gatewayKey, cfg.APIKey)
	a.smsService = smsApp.NewSmsService(smsRepo, a.deviceService, gatewayClient, bus)
	a.smsService.SetMaxRetries(cfg.MaxRetries)
	a.smsService.SetCallbackAllowedHosts(cfg.CallbackAllowedHosts)
	a.smsService.SetLogger(log)
	a.webhookService = webhookApp.NewWebhookService(inbound, a.smsService,
		callback.NewSender(cfg.SigningSecret(), cfg.WebhookTimeout, cfg.AllowPrivateCallbacks), bus)
	a.webhookService.SetLogger(log)
	analyticsCache := cache.New[any](256, cfg.CacheTTL)
	analytics := analyticsApp.NewService(a.smsService, a.webhookService)
	analytics.SetCache(analyticsCache)

	// 4. Job queues (JetStream) and their workers
	a.queue = queue.NewManager(a.nats.JS, queue.NewDeadStore(a.db), log)
	a.queue.Define(queue.Config{
		Name:        smsApp.QueueDispatch,
		Concurrency: cfg.DispatchWorkers,
		// Dispatch outcomes are tracked on the message itself (retry_count / FAILED);
		// job attempts only count infrastructure errors such as a locked database.
		MaxAttempts: 10,
		Timeout:     cfg.GatewayTimeout + 15*time.Second,
		Handler:     a.smsService.HandleDispatchJob,
	})
	a.queue.Define(queue.Config{
		Name:        webhookApp.QueueCallback,
		Concurrency: cfg.CallbackWorkers,
		MaxAttempts: cfg.CallbackMaxAttempts,
		Backoff:     []time.Duration{10 * time.Second, 30 * time.Second, 2 * time.Minute, 10 * time.Minute, 30 * time.Minute},
		Timeout:     4*cfg.WebhookTimeout + 10*time.Second, // the sender retries quickly before giving up
		Handler:     a.webhookService.HandleCallbackJob,
	})
	a.smsService.SetJobs(a.queue)
	a.smsService.SetGatewaySecrets(a.enrollment.SecretForDevice)
	a.webhookService.SetJobs(a.queue)

	// 5. One-time import of the legacy JSON snapshot
	if err := importLegacy(ctx, cfg.LegacyDataFile, smsRepo, deviceAdapters.NewSQLiteDeviceRepository(a.db), inbound, log); err != nil {
		return nil, err
	}
	deviceCache.Purge()

	// 6. HTTP
	a.router = a.routes(analytics, func(r *http.Request) any {
		return a.systemStatus(r.Context(), deviceCache.Stats(), analyticsCache.Stats())
	})
	a.server = &http.Server{
		Addr:         fmt.Sprintf(":%d", cfg.Port),
		Handler:      a.router,
		ReadTimeout:  15 * time.Second,
		WriteTimeout: 15 * time.Second,
		IdleTimeout:  60 * time.Second,
	}
	return a, nil
}

func (a *App) routes(analytics *analyticsApp.Service, system func(*http.Request) any) *chi.Mux {
	deviceHandler := deviceDelivery.NewDeviceHandler(a.deviceService, a.enrollment)
	deviceAuth := func(ctx context.Context, token string) (string, error) {
		d, err := a.enrollment.Authenticate(ctx, token)
		if err != nil {
			return "", err
		}
		return d.ID, nil
	}
	smsHandler := smsDelivery.NewSmsHandler(a.smsService)
	webhookHandler := webhookDelivery.NewWebhookHandler(a.webhookService)
	eventsHandler := eventsDelivery.NewEventsHandler(a.hub, eventbus.NewNATS(a.nats.Conn, a.log))
	metricsHandler := metricsDelivery.NewMetricsHandler(a.smsService, a.deviceService)
	analyticsHandler := analyticsDelivery.NewAnalyticsHandler(analytics)
	queueHandler := queueDelivery.NewQueueHandler(a.queue, system)

	r := chi.NewRouter()
	r.Use(middleware.RequestID)
	r.Use(httputils.RequestID)
	r.Use(httputils.CORS(a.cfg.AllowedOrigins))
	r.Use(middleware.RealIP)
	r.Use(httputils.AccessLog(a.log))
	r.Use(middleware.Recoverer)

	r.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		status, code := "ONLINE", http.StatusOK
		if err := a.db.PingContext(r.Context()); err != nil || !a.nats.Conn.IsConnected() {
			status, code = "DEGRADED", http.StatusServiceUnavailable
		}
		httputils.WriteJSON(w, code, map[string]any{
			"status": status, "gateway": "SMS Gateway Backend", "timestamp": time.Now().UTC().Format(time.RFC3339),
		})
	})

	r.Route("/v1", func(v1 chi.Router) {
		// Long-lived SSE stream (no 30s timeout): the dashboard and phones both listen.
		v1.With(httputils.AdminOrDeviceAuth(a.cfg.APIKey, deviceAuth)).Get("/events/stream", eventsHandler.StreamEvents)

		v1.Group(func(api chi.Router) {
			api.Use(middleware.Timeout(30 * time.Second))
			// shortcut: global concurrency cap, not per-client rate limiting; add httprate if exposed publicly
			api.Use(middleware.ThrottleBacklog(50, 200, 10*time.Second))

			// Public: the one-time enrollment code is the credential (rate-limited per IP).
			deviceHandler.RegisterPublicRoutes(api)

			// Phones: device token only — the shared API key is not accepted here.
			api.Group(func(dev chi.Router) {
				dev.Use(httputils.DeviceAuth(deviceAuth))
				deviceHandler.RegisterDeviceRoutes(dev)
				smsHandler.RegisterDeviceRoutes(dev)
				webhookHandler.RegisterDeviceRoutes(dev)
			})

			// Either: an admin may register a device by hand (a phone may update only itself),
			// and the phone app reads metrics, activity and message history for its own screens.
			api.Group(func(both chi.Router) {
				both.Use(httputils.AdminOrDeviceAuth(a.cfg.APIKey, deviceAuth))
				deviceHandler.RegisterSharedRoutes(both)
				smsHandler.RegisterReadRoutes(both)
				metricsHandler.RegisterRoutes(both)
				both.Get("/activities", eventsHandler.ListRecentActivities)
			})

			// Dashboard / integrations: shared API key.
			api.Group(func(adm chi.Router) {
				adm.Use(httputils.APIKeyAuth(a.cfg.APIKey))
				deviceHandler.RegisterAdminRoutes(adm)
				smsHandler.RegisterAdminRoutes(adm)
				webhookHandler.RegisterAdminRoutes(adm)
				analyticsHandler.RegisterRoutes(adm)
				queueHandler.RegisterRoutes(adm)
				adm.Post("/events/broadcast", eventsHandler.BroadcastCustomEvent)
			})
		})
	})
	return r
}

// Start launches the background machinery (queue workers, monitors) without HTTP.
func (a *App) Start(ctx context.Context) error {
	if err := a.queue.Start(ctx); err != nil {
		return err
	}
	bg, cancel := context.WithCancel(context.Background())
	a.stopBg = cancel
	a.deviceService.StartOfflineMonitor(bg, 30*time.Second, 90*time.Second)
	a.smsService.StartReconciler(bg, time.Minute, 2*time.Minute)
	return nil
}

func (a *App) Run(ctx context.Context) error {
	if err := a.Start(ctx); err != nil {
		return err
	}
	defer a.Close()

	serverErr := make(chan error, 1)
	go func() {
		a.log.Info().Int("port", a.cfg.Port).Str("env", a.cfg.AppEnv).Str("db", a.cfg.DBPath).Msg("SMS Gateway API listening")
		if err := a.server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			serverErr <- err
		}
	}()

	select {
	case err := <-serverErr:
		return err
	case <-ctx.Done():
		a.log.Info().Msg("shutting down")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		return a.server.Shutdown(shutdownCtx)
	}
}

// Close stops workers, then NATS, then the database (in that order). Safe to call twice.
func (a *App) Close() {
	if a.stopBg != nil {
		a.stopBg()
		a.stopBg = nil
	}
	if a.queue != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		a.queue.Stop(ctx)
		cancel()
		a.queue = nil
	}
	if a.bridge != nil {
		_ = a.bridge.Unsubscribe()
		a.bridge = nil
	}
	if a.nats != nil {
		a.nats.Close()
		a.nats = nil
	}
	if a.db != nil {
		_ = a.db.Close()
		a.db = nil
	}
}

// Accessors used by tests and tooling.
func (a *App) Router() *chi.Mux                         { return a.router }
func (a *App) SmsService() *smsApp.SmsService           { return a.smsService }
func (a *App) DeviceService() *deviceApp.DeviceService  { return a.deviceService }
func (a *App) Enrollment() *deviceApp.EnrollmentService { return a.enrollment }
func (a *App) Hub() *sse.Hub                            { return a.hub }
func (a *App) Queue() *queue.Manager                    { return a.queue }

func (a *App) systemStatus(ctx context.Context, deviceCache, analyticsCache cache.Stats) map[string]any {
	out := map[string]any{
		"uptime_sec": int(time.Since(a.startedAt).Seconds()),
		"database":   map[string]any{"driver": "sqlite (modernc.org/sqlite)", "path": a.cfg.DBPath},
		"cache":      map[string]any{"devices": deviceCache, "analytics": analyticsCache},
	}
	if fi, err := os.Stat(a.cfg.DBPath); err == nil {
		out["database"].(map[string]any)["size_bytes"] = fi.Size()
	}
	nats := map[string]any{"connected": a.nats.Conn.IsConnected(), "embedded": true, "port": a.cfg.NatsPort, "store_dir": a.cfg.NatsStoreDir}
	if info, err := a.nats.JS.AccountInfo(ctx); err == nil {
		nats["jetstream"] = map[string]any{"streams": info.Streams, "consumers": info.Consumers, "store_bytes": info.Store, "memory_bytes": info.Memory}
	}
	out["nats"] = nats
	return out
}
