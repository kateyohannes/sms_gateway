package database

// migrations run in order; never edit an applied entry — append a new one.
var migrations = []string{
	// 1: core tables
	`
CREATE TABLE sms_messages (
	id              TEXT PRIMARY KEY,
	recipient       TEXT    NOT NULL,
	recipient_key   TEXT    NOT NULL,          -- last 9 digits, groups +CC / 0-prefixed forms
	body            TEXT    NOT NULL,
	sim_slot        INTEGER NOT NULL DEFAULT 1,
	priority        TEXT    NOT NULL DEFAULT 'normal',
	device_id       TEXT    NOT NULL DEFAULT '',
	sim_used        TEXT    NOT NULL DEFAULT '',
	status          TEXT    NOT NULL,
	error_code      TEXT    NOT NULL DEFAULT '',
	error_message   TEXT    NOT NULL DEFAULT '',
	latency_ms      INTEGER NOT NULL DEFAULT 0,
	retry_count     INTEGER NOT NULL DEFAULT 0,
	callback_url    TEXT    NOT NULL DEFAULT '',
	next_attempt_at INTEGER NOT NULL DEFAULT 0, -- earliest time the dispatch worker may try again
	created_at      INTEGER NOT NULL,
	updated_at      INTEGER NOT NULL,
	delivered_at    INTEGER
);
CREATE INDEX idx_sms_created   ON sms_messages(created_at DESC, id DESC);
CREATE INDEX idx_sms_status    ON sms_messages(status, created_at);
CREATE INDEX idx_sms_recipient ON sms_messages(recipient_key, created_at);
CREATE INDEX idx_sms_device    ON sms_messages(device_id);

CREATE TABLE devices (
	id               TEXT PRIMARY KEY,
	name             TEXT    NOT NULL,
	ip_address       TEXT    NOT NULL,
	port             INTEGER NOT NULL,
	status           TEXT    NOT NULL,
	battery_level    INTEGER NOT NULL DEFAULT 0,
	signal_strength  TEXT    NOT NULL DEFAULT '',
	sim_slots        TEXT    NOT NULL DEFAULT '[]', -- JSON array of SimInfo
	active_sim_count INTEGER NOT NULL DEFAULT 0,
	uptime_sec       INTEGER NOT NULL DEFAULT 0,
	last_heartbeat   INTEGER NOT NULL,
	created_at       INTEGER NOT NULL,
	updated_at       INTEGER NOT NULL
);
CREATE INDEX idx_devices_status ON devices(status, last_heartbeat);

CREATE TABLE inbound_sms (
	id              TEXT PRIMARY KEY,
	sender          TEXT    NOT NULL,
	sender_key      TEXT    NOT NULL,
	body            TEXT    NOT NULL,
	device_ts       INTEGER NOT NULL DEFAULT 0, -- timestamp reported by the phone (ms)
	subscription_id INTEGER NOT NULL DEFAULT 0,
	device_id       TEXT    NOT NULL DEFAULT '',
	sim_slot        INTEGER NOT NULL DEFAULT 0,
	received_at     INTEGER NOT NULL
);
CREATE INDEX idx_inbound_received ON inbound_sms(received_at DESC);
CREATE INDEX idx_inbound_sender   ON inbound_sms(sender_key, received_at);

CREATE TABLE dead_jobs (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	queue      TEXT    NOT NULL,
	payload    TEXT    NOT NULL,
	error      TEXT    NOT NULL DEFAULT '',
	attempts   INTEGER NOT NULL DEFAULT 0,
	failed_at  INTEGER NOT NULL
);
CREATE INDEX idx_dead_jobs_queue ON dead_jobs(queue, failed_at DESC);
`,
	// 2: device enrollment (one-time codes) and per-device tokens
	`
CREATE TABLE enrollments (
	id          TEXT PRIMARY KEY,
	code_hash   TEXT    NOT NULL UNIQUE, -- sha256 of the one-time code; the code itself is never stored
	name        TEXT    NOT NULL DEFAULT '',
	created_at  INTEGER NOT NULL,
	expires_at  INTEGER NOT NULL,
	used_at     INTEGER,
	device_id   TEXT    NOT NULL DEFAULT '',
	revoked_at  INTEGER
);
CREATE INDEX idx_enrollments_created ON enrollments(created_at DESC);

ALTER TABLE devices ADD COLUMN token_hash  TEXT    NOT NULL DEFAULT ''; -- sha256 of the device token
ALTER TABLE devices ADD COLUMN enrolled_at INTEGER NOT NULL DEFAULT 0;
CREATE INDEX idx_devices_token ON devices(token_hash) WHERE token_hash <> '';

-- Server-generated secrets (e.g. the key gateway secrets are derived from).
CREATE TABLE server_secrets (
	name       TEXT PRIMARY KEY,
	value      BLOB    NOT NULL,
	created_at INTEGER NOT NULL
);
`,
}
