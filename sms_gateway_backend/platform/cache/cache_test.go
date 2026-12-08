package cache

import (
	"errors"
	"testing"
	"time"
)

func TestLRUEvictionAndTTL(t *testing.T) {
	now := time.Unix(0, 0)
	c := New[int](2, time.Second)
	c.now = func() time.Time { return now }

	c.Set("a", 1)
	c.Set("b", 2)
	c.Get("a")    // a is now most recently used
	c.Set("c", 3) // evicts b
	if _, ok := c.Get("b"); ok {
		t.Fatal("b should have been evicted")
	}
	if v, ok := c.Get("a"); !ok || v != 1 {
		t.Fatal("a should survive")
	}

	now = now.Add(2 * time.Second)
	if _, ok := c.Get("a"); ok {
		t.Fatal("a should have expired")
	}
	if s := c.Stats(); s.Hits != 2 || s.Misses != 2 {
		t.Fatalf("stats = %+v", s)
	}
}

func TestDeletePrefixAndGetOrLoad(t *testing.T) {
	c := New[string](10, 0)
	c.Set("dev:1", "x")
	c.Set("dev:2", "y")
	c.Set("sms:1", "z")
	c.DeletePrefix("dev:")
	if c.Stats().Size != 1 {
		t.Fatalf("size = %d", c.Stats().Size)
	}

	calls := 0
	load := func() (string, error) { calls++; return "v", nil }
	_, _ = c.GetOrLoad("k", load)
	_, _ = c.GetOrLoad("k", load)
	if calls != 1 {
		t.Fatalf("loader called %d times", calls)
	}
	if _, err := c.GetOrLoad("bad", func() (string, error) { return "", errors.New("boom") }); err == nil {
		t.Fatal("error should propagate")
	}
	if _, ok := c.Get("bad"); ok {
		t.Fatal("failed loads must not be cached")
	}
}
