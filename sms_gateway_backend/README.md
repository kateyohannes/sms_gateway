# SMS Mobile Gateway Backend (Go)

Clean, production-grade Go REST API backend for managing SMS Mobile Gateway devices, dispatching outbound SMS, receiving real-time delivery callbacks, and ingesting inbound cellular messages.

---

## Features

- **Device Management**: Register and manage Android Gateway nodes running the Mobile Gateway app, track online/offline status, signal quality, active SIMs, and battery level.
- **SMS Dispatch (`POST /v1/sms`)**:
  - Direct HTTP dispatch to online gateway devices (`http://<device_ip>:8080/api/v1/sms`).
  - SIM slot selection (SIM 1 / SIM 2).
  - Priority routing & per-message webhook callback URL support.
  - Failover & queueing when devices are temporarily unavailable.
- **Mobile Webhook Receivers (`/v1/webhooks/mobile/*`)**:
  - Ingests delivery callbacks (`sms.status_update`) from mobile devices.
  - Ingests incoming cellular SMS (`sms.received`) forwarded by the mobile app.
  - Asynchronously relays delivery status events to custom per-message `callback_url` webhooks.
- **Realtime Server-Sent Events (SSE)**:
  - Live event push (`GET /v1/events/stream`) with topic filtering (`?topic=sms`, `?topic=devices`, `?topic=all`).
  - Automatic event emissions: `sms.created`, `sms.queued`, `sms.sending`, `sms.dispatched`, `sms.status_update`, `sms.failed`, `sms.incoming`, `device.registered`, `device.heartbeat`, `device.offline`, `webhook.status_received`, `webhook.ping`.
  - In-memory recent activities log buffer (`GET /v1/activities`).
  - Custom alert broadcast channel (`POST /v1/events/broadcast`).
- **Metrics & Telemetry (`GET /v1/metrics`)**:
  - Live throughput, delivery rate %, avg latency ms, and active SIM slots.
- **Clean Architecture**: Follows clean domain-driven design matching reference patterns (`internal/`, `pkg/`, `platform/`, `config/`).

---

## Architecture

Everything runs inside the single Go binary. There are no external services to install: no database server, no NATS server, no Docker.

| Concern | Implementation |
|---|---|
| Storage | **SQLite** via `modernc.org/sqlite` (pure Go, no CGO): WAL mode, `busy_timeout`, migrations in `platform/database/migrations.go`. Tables: `sms_messages`, `devices`, `inbound_sms`, `dead_jobs`. |
| Caching | In-memory LRU + TTL cache (`platform/cache`). It fronts the device repository (every write clears it) and analytics/conversation results (keyed by a data version, so any write makes old entries unreachable). |
| Internal events | **Embedded NATS server** (`platform/messaging`), connected in-process, so no TCP port by default. Services publish on `gw.events.<type>` (`pkg/eventbus`); a bridge subscriber feeds the SSE stream (`/v1/events/stream`, `/v1/activities`). |
| Jobs and workers | **JetStream** work-queue stream `GW_JOBS` (on disk in `NATS_STORE_DIR`) with one durable consumer per queue (`internal/queue`). Worker pools fetch with explicit acks; failures are retried with backoff; jobs that exhaust their attempts go to the `dead_jobs` table. |
| Logging | **zerolog**: console output in development, JSON otherwise (`LOG_FORMAT`). One access-log line per request. |

### Queues

| Queue | Job | Behaviour |
|---|---|---|
| `sms_dispatch` | Push a `QUEUED` message to an online phone | Waits without using up retries while no phone is online. An unreachable phone re-queues the message with backoff until `MAX_RETRIES`, then it becomes `FAILED`. Claiming is atomic in SQLite, so a device pull and a worker never send the same message twice. |
| `callback_deliver` | POST a status update to the message's `callback_url` (HMAC-signed) | Retried at 10s, 30s, 2m, 10m and 30m; dead-lettered after `CALLBACK_MAX_ATTEMPTS`. |

A reconciler re-enqueues `QUEUED` messages that have been idle for 2 minutes. This covers jobs lost before they were persisted, and messages imported from the legacy JSON file.

### Upgrading from the JSON snapshot

If `DATA_FILE` (default `data/state.json`) exists on start, it is imported into SQLite once and then renamed `state.json.imported-<unix>`. Rows that already exist are skipped, and imported devices start `OFFLINE` until they heartbeat.

## Endpoints

| Method | Path | Description |
|---|---|---|
| `GET` | `/healthz` | Health check probe |
| `POST` | `/v1/devices/enrollments` | Create a one-time enrollment code (admin) |
| `GET` | `/v1/devices/enrollments` | List enrollment codes and their status (admin) |
| `DELETE` | `/v1/devices/enrollments/{id}` | Revoke an unused code (admin) |
| `POST` | `/v1/devices/enroll` | Phone redeems a code; returns `device_token` + `gateway_secret` |
| `POST` | `/v1/devices/{id}/revoke` | Revoke a phone's device token (admin) |
| `POST` | `/v1/devices/register` | Register / update a device (a device token may only update itself) |
| `POST` | `/v1/devices/heartbeat` | Gateway node heartbeat & battery status |
| `GET` | `/v1/devices` | List registered gateway devices |
| `GET` | `/v1/devices/{id}` | Get gateway device details |
| `POST` | `/v1/sms` | Dispatch outbound SMS message |
| `POST` | `/v1/sms/batch` | Queue up to 1,000 messages in one request (`messages[]` + optional `defaults`); invalid items are reported per index |
| `GET` | `/v1/sms` | List SMS messages (supports pagination, filtering) |
| `GET` | `/v1/sms/{id}` | Get SMS delivery status |
| `POST` | `/v1/sms/{id}/retry` | Retry a FAILED or QUEUED message as a new message (409 for any other status) |
| `POST` | `/v1/webhooks/mobile/status` | Ingest status callback from mobile app |
| `POST` | `/v1/webhooks/mobile/incoming` | Ingest incoming cellular SMS from mobile app |
| `GET` | `/v1/inbound` | List incoming cellular messages |
| `GET` | `/v1/events/stream` | **Realtime Server-Sent Events (SSE)** stream |
| `GET` | `/v1/activities` | Recent realtime activities buffer |
| `POST` | `/v1/events/broadcast` | Broadcast custom event/alert to active SSE streams |
| `GET` | `/v1/metrics` | Overall throughput, delivery rate, and gateway telemetry |
| `GET` | `/v1/analytics/summary` | Totals vs the previous window, time series, latency percentiles + histogram, grouped failure reasons, top destinations/devices/SIMs/recipients, weekday × hour heatmap. Query: `from`, `to` (RFC 3339 or Unix ms), `bucket` (sec), `tz_offset` (min east of UTC), `heatmap_days` |
| `GET` | `/v1/conversations` | Outbound + inbound threaded per number. Query: `q`, `filter=awaiting\|failed`, `page`, `per_page` |
| `GET` | `/v1/conversations/{number}` | One thread (oldest → newest, `limit` newest entries) with per-number stats |
| `GET` | `/v1/queues` | Every queue: pending, in flight, processed, retried, snoozed, dead letters, concurrency, paused, last error |
| `GET` | `/v1/queues/{name}` | One queue's stats |
| `PATCH` | `/v1/queues/{name}` | Change at runtime: `{"paused": true, "concurrency": 8}` (concurrency 1–64) |
| `POST` | `/v1/queues/{name}/pause`, `/resume` | Stop or restart fetching. Pending jobs stay in JetStream |
| `GET` | `/v1/queues/dead` | Dead-lettered jobs (`?queue=&limit=`) |
| `POST` | `/v1/queues/dead/{id}/retry` | Re-enqueue a dead letter as a fresh job |
| `DELETE` | `/v1/queues/dead/{id}` | Discard a dead letter |
| `GET` | `/v1/system` | Uptime, database path/size, cache hit rates, embedded NATS/JetStream usage |

---

## Authentication

There are two kinds of caller, and each has its own credential:

| Caller | Credential | Endpoints |
|---|---|---|
| Dashboard / integrations (admin) | Shared `API_KEY`: `X-API-Key: <key>`, `Authorization: Bearer <key>` or Basic auth | Everything except the device endpoints below |
| Phone (device) | Its own **device token**: `Authorization: Bearer gwd_…` | `POST /v1`, `/v1/webhooks/test`, `/v1/webhooks/mobile/*`, `/v1/devices/heartbeat`, `/v1/devices/offline`, `/v1/devices/{own id}/pull` |
| Either | API key or device token | `GET /v1/events/stream`, `GET /v1/metrics`, `GET /v1/activities`, `GET /v1/sms[/{id}]` (read-only views the phone app shows); `POST /v1/devices/register` (a device may only register itself) |
| Anyone with a code | One-time enrollment code | `POST /v1/devices/enroll` |

Device endpoints **do not accept the shared API key**. A leaked key therefore can't impersonate a phone, and each phone can be revoked on its own. A device token can only act as its own device; any other device ID gets 403.

### Enrolling a phone

In the dashboard, open **Devices → Add device**. In the phone app, open **Settings → Device enrollment** and enter the backend URL and the code. Under the hood:

1. **Create a code (admin):** `POST /v1/devices/enrollments {"name": "Shop phone", "ttl_minutes": 30}` returns a one-time code such as `K7QM-2XRD-9PWA`, which is shown only once. It also returns `suggested_urls`, the LAN addresses the phone can use to reach this server. Only a SHA-256 of the code is stored.
2. **Enroll the phone:** the phone calls `POST /v1/devices/enroll {"code": "...", "id": "...", "ip_address": "...", "port": 8080, "sim_slots": [...]}`. Codes are case-insensitive, dashes are optional, and O/I/L are read as 0/1. A code works once, until it expires (1 minute to 7 days) or is revoked. After 10 wrong codes from one IP, that IP is blocked for 15 minutes.
3. **Store the credentials:** the response has two, each shown once.
   - `device_token` (`gwd_…`): the phone sends it on every request. Only its SHA-256 is stored.
   - `gateway_secret` (`gws_…`): the backend presents it as `Authorization: Bearer …` when it pushes an SMS to the phone. It's derived as HMAC(server key, device ID), so it's never stored. The server key is generated once and kept in SQLite.
4. **Manage access (admin):**
   - `GET /v1/devices/enrollments` lists codes with status `PENDING`, `USED`, `EXPIRED` or `REVOKED`. Codes are never listed.
   - `DELETE /v1/devices/enrollments/{id}` revokes an unused code.
   - `POST /v1/devices/{id}/revoke` invalidates a phone's token and marks it offline; the phone must enroll again.

Events: `enrollment.created`, `device.enrolled`, `device.revoked`.

---

## Callbacks

`callback_url` on `POST /v1/sms` must be `http`/`https`, may be restricted with
`CALLBACK_ALLOWED_HOSTS`, and cannot reach loopback/private addresses unless
`ALLOW_PRIVATE_CALLBACKS=true` (local testing only). Callbacks never carry the API key.
Each one is signed; verify it like this:

```
X-Gateway-Timestamp: <unix seconds>
X-Gateway-Signature: sha256=<hex HMAC-SHA256(secret, "<timestamp>.<raw body>")>
```

`secret` is `WEBHOOK_SIGNING_SECRET`, or `API_KEY` when that is unset. Failed callbacks are retried by the `callback_deliver` queue with backoff, and end up in the dead letters (`GET /v1/queues/dead`) after `CALLBACK_MAX_ATTEMPTS`.

## Running the Server

Data lives in SQLite at `DB_PATH` (default `data/gateway.db`) and the job queue in `NATS_STORE_DIR` (default `data/nats`), so both survive restarts. Back up the `data/` directory. The binary is fully self-contained and needs no other services.

```bash
cp .env.example .env              # then set API_KEY=$(openssl rand -hex 24)
go test -race ./...               # unit + API + end-to-end (fake phone) tests
go run ./cmd/server               # refuses to start without a strong API_KEY
```

## Local end-to-end test with a real phone

1. Put the Mac and the Android phone on the same Wi-Fi. Find the Mac's IP (`ipconfig getifaddr en0`).
2. Start the backend: `go run ./cmd/server` (port 8090).
3. Run the app with the same key and backend URL baked in as defaults:
   ```bash
   flutter run --dart-define=GATEWAY_API_KEY=<API_KEY> --dart-define=GATEWAY_API_ENDPOINT=http://<mac-ip>:8090/v1
   ```
   (or enter them in the app's Settings). Grant the SMS permissions. A "SMS Gateway running"
   notification confirms the foreground service. For the emulator, use `http://10.0.2.2:8090/v1`.
4. Within a few seconds the phone registers: `curl -H "X-API-Key: <API_KEY>" localhost:8090/v1/devices`
5. Send an SMS through the backend:
   ```bash
   curl -X POST localhost:8090/v1/sms -H "X-API-Key: <API_KEY>" -H "Content-Type: application/json" \
     -d '{"to":"+15551234567","message":"hello from local e2e"}'
   ```
6. Watch status: `curl -H "X-API-Key: <API_KEY>" localhost:8090/v1/sms/<id>` should go SENT then DELIVERED,
   and `curl -N -H "X-API-Key: <API_KEY>" localhost:8090/v1/events/stream` shows live events.
7. Lock the phone screen and repeat step 5: it should still send.
8. Restart the backend: `/v1/sms` history is still there.
