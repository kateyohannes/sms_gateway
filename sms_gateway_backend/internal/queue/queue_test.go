package queue

import (
	"context"
	"errors"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"sms_gateway_backend/platform/database"
	"sms_gateway_backend/platform/logger"
	"sms_gateway_backend/platform/messaging"
)

func setup(t *testing.T) (*Manager, func()) {
	t.Helper()
	dir := t.TempDir()
	nats, err := messaging.Start(messaging.Config{StoreDir: filepath.Join(dir, "nats")}, logger.Nop())
	if err != nil {
		t.Fatal(err)
	}
	db, err := database.Open(context.Background(), filepath.Join(dir, "q.db"))
	if err != nil {
		t.Fatal(err)
	}
	m := NewManager(nats.JS, NewDeadStore(db), logger.Nop())
	return m, func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		m.Stop(ctx)
		nats.Close()
		_ = db.Close()
	}
}

func waitFor(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for %s", what)
}

func TestSuccessRetryDeadAndSnooze(t *testing.T) {
	m, done := setup(t)
	defer done()
	ctx := context.Background()

	var okRuns, flakyRuns, badRuns, snoozeRuns atomic.Int32
	fast := []time.Duration{10 * time.Millisecond}
	m.Define(Config{Name: "ok", Concurrency: 2, Handler: func(context.Context, Job) error { okRuns.Add(1); return nil }})
	m.Define(Config{Name: "flaky", MaxAttempts: 5, Backoff: fast, Handler: func(_ context.Context, j Job) error {
		flakyRuns.Add(1)
		if j.Attempt < 2 {
			return errors.New("temporary")
		}
		return nil
	}})
	m.Define(Config{Name: "bad", MaxAttempts: 3, Backoff: fast, Handler: func(context.Context, Job) error {
		badRuns.Add(1)
		return errors.New("always fails")
	}})
	m.Define(Config{Name: "snooze", MaxAttempts: 1, Handler: func(_ context.Context, j Job) error {
		if snoozeRuns.Add(1) < 3 {
			return Snooze(10 * time.Millisecond) // must not count as an attempt
		}
		return nil
	}})
	if err := m.Start(ctx); err != nil {
		t.Fatal(err)
	}

	for i := 0; i < 5; i++ {
		if _, err := m.Enqueue(ctx, "ok", map[string]int{"i": i}, 0); err != nil {
			t.Fatal(err)
		}
	}
	_, _ = m.Enqueue(ctx, "flaky", "x", 0)
	_, _ = m.Enqueue(ctx, "bad", "x", 0)
	_, _ = m.Enqueue(ctx, "snooze", "x", 0)

	waitFor(t, "ok jobs", func() bool { return okRuns.Load() == 5 })
	waitFor(t, "flaky to succeed on 3rd try", func() bool { return flakyRuns.Load() == 3 })
	waitFor(t, "bad to reach dead letters", func() bool { n, _ := m.dead.Count(ctx, "bad"); return n == 1 })
	waitFor(t, "snooze to finish", func() bool { return snoozeRuns.Load() == 3 })
	if badRuns.Load() != 3 {
		t.Fatalf("bad ran %d times, want MaxAttempts=3", badRuns.Load())
	}
	if n, _ := m.dead.Count(ctx, "snooze"); n != 0 {
		t.Fatal("snoozes must not exhaust attempts")
	}

	stats, err := m.Stats(ctx)
	if err != nil {
		t.Fatal(err)
	}
	byName := map[string]Stats{}
	for _, s := range stats {
		byName[s.Name] = s
	}
	if byName["ok"].Processed != 5 || byName["flaky"].Retried != 2 || byName["bad"].DeadLetters != 1 {
		t.Fatalf("stats = %+v", byName)
	}

	// Retrying the dead letter re-runs it (and it dies again after 3 attempts).
	dead, _ := m.dead.List(ctx, "bad", 10)
	if _, err := m.RetryDead(ctx, dead[0].ID); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "retried dead job to run again", func() bool { return badRuns.Load() == 6 })
}

func TestPauseResumeAndDelay(t *testing.T) {
	m, done := setup(t)
	defer done()
	ctx := context.Background()

	var runs atomic.Int32
	var ranAt atomic.Int64
	m.Define(Config{Name: "work", Handler: func(context.Context, Job) error { ranAt.Store(time.Now().UnixMilli()); runs.Add(1); return nil }})
	if err := m.Start(ctx); err != nil {
		t.Fatal(err)
	}
	paused := true
	if _, err := m.Update(ctx, "work", &paused, nil); err != nil {
		t.Fatal(err)
	}
	_, _ = m.Enqueue(ctx, "work", 1, 0)
	time.Sleep(300 * time.Millisecond)
	if runs.Load() != 0 {
		t.Fatal("paused queue ran a job")
	}
	if s, _ := m.statsFor(ctx, "work"); s.Pending != 1 {
		t.Fatalf("pending = %d, want 1", s.Pending)
	}
	paused = false
	_, _ = m.Update(ctx, "work", &paused, nil)
	waitFor(t, "resumed job", func() bool { return runs.Load() == 1 })

	start := time.Now()
	_, _ = m.Enqueue(ctx, "work", 2, 400*time.Millisecond)
	waitFor(t, "delayed job", func() bool { return runs.Load() == 2 })
	if got := time.UnixMilli(ranAt.Load()).Sub(start); got < 350*time.Millisecond {
		t.Fatalf("delayed job ran after %v, want >= 400ms", got)
	}

	bad := 0
	if _, err := m.Update(ctx, "work", nil, &bad); err == nil {
		t.Fatal("concurrency 0 should be rejected")
	}
	if _, err := m.Enqueue(ctx, "nope", 1, 0); !errors.Is(err, ErrUnknownQueue) {
		t.Fatalf("unknown queue err = %v", err)
	}
}
