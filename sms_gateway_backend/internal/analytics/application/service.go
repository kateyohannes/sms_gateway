// Package application computes dashboard analytics and conversation threads
// from the stored outbound and inbound messages.
//
// shortcut: everything is computed per request by scanning all messages held in
// memory. That is fine for the in-memory store; with a database these become
// GROUP BY queries (or pre-aggregated rollups) behind the same response shapes.
package application

import (
	"context"
	"fmt"
	"math"
	"regexp"
	"sort"
	"strconv"
	"time"

	smsDomain "sms_gateway_backend/internal/sms/domain"
	webhookDomain "sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/phone"
	"sms_gateway_backend/platform/cache"
)

// MessageSource provides every outbound message, newest first.
type MessageSource interface {
	AllMessages(ctx context.Context) ([]*smsDomain.SmsMessage, error)
	MessagesBetween(ctx context.Context, from, to time.Time) ([]*smsDomain.SmsMessage, error)
	MessagesTo(ctx context.Context, key string) ([]*smsDomain.SmsMessage, error)
	DataVersion() uint64
}

// InboundSource provides received SMS, newest first (limit <= 0 means all).
type InboundSource interface {
	ListInbound(ctx context.Context, limit int) []*webhookDomain.IncomingSmsEvent
	InboundBetween(ctx context.Context, from, to time.Time) ([]*webhookDomain.IncomingSmsEvent, error)
	InboundFrom(ctx context.Context, key string) ([]*webhookDomain.IncomingSmsEvent, error)
	DataVersion() uint64
}

type Service struct {
	sms     MessageSource
	inbound InboundSource
	cache   *cache.Cache[any]
	now     func() time.Time
}

// SetCache enables result caching. Keys include the data versions of the message
// and inbound stores, so any write makes earlier results unreachable at once;
// the cache TTL only bounds memory.
func (s *Service) SetCache(c *cache.Cache[any]) { s.cache = c }

func (s *Service) versionKey() string {
	v := fmt.Sprintf("s%d", s.sms.DataVersion())
	if s.inbound != nil {
		v += fmt.Sprintf("i%d", s.inbound.DataVersion())
	}
	return v
}

func cached[T any](s *Service, key string, load func() (T, error)) (T, error) {
	if s.cache == nil {
		return load()
	}
	v, err := s.cache.GetOrLoad(key+"|"+s.versionKey(), func() (any, error) { return load() })
	if err != nil {
		var zero T
		return zero, err
	}
	return v.(T), nil
}

func NewService(sms MessageSource, inbound InboundSource) *Service {
	return &Service{sms: sms, inbound: inbound, now: time.Now}
}

// ---------- Summary ----------

type SummaryQuery struct {
	From        time.Time
	To          time.Time
	BucketSec   int // 0 = auto
	TZOffsetMin int // minutes east of UTC, used for the weekday × hour heatmap
	HeatmapDays int
}

type Totals struct {
	Total       int      `json:"total"`
	Delivered   int      `json:"delivered"` // SENT + DELIVERED
	Confirmed   int      `json:"confirmed"` // DELIVERED only (carrier receipt)
	Failed      int      `json:"failed"`
	InFlight    int      `json:"inflight"` // QUEUED + SENDING
	Queued      int      `json:"queued"`
	SuccessRate *float64 `json:"success_rate"` // delivered / (delivered + failed) × 100; null when nothing settled
	P50Ms       *float64 `json:"p50_ms"`
	P95Ms       *float64 `json:"p95_ms"`
	P99Ms       *float64 `json:"p99_ms"`
}

type Bucket struct {
	T         time.Time `json:"t"`
	Delivered int       `json:"delivered"`
	InFlight  int       `json:"inflight"`
	Failed    int       `json:"failed"`
}

type HistBin struct {
	FromMs int64 `json:"from_ms"`
	ToMs   int64 `json:"to_ms"`
	Count  int   `json:"count"`
}

type Count struct {
	Key   string `json:"key"`
	Count int    `json:"count"`
}

type Range struct {
	From      time.Time `json:"from"`
	To        time.Time `json:"to"`
	BucketSec int       `json:"bucket_sec"`
}

type Latency struct {
	Samples   int       `json:"samples"`
	Histogram []HistBin `json:"histogram"`
}

type Summary struct {
	Range        Range      `json:"range"`
	Totals       Totals     `json:"totals"`
	Previous     Totals     `json:"previous"` // same-length window immediately before From
	Timeseries   []Bucket   `json:"timeseries"`
	Latency      Latency    `json:"latency"`
	Errors       []Count    `json:"errors"`
	Destinations []Count    `json:"destinations"`
	Devices      []Count    `json:"devices"`
	Sims         []Count    `json:"sims"`
	Recipients   []Count    `json:"recipients"`
	Heatmap      [7][24]int `json:"heatmap"` // [Mon..Sun][hour], in the client's time zone
	HeatmapDays  int        `json:"heatmap_days"`
	Inbound      int        `json:"inbound"`
	Scanned      int        `json:"scanned"` // messages examined, for transparency
}

var bucketSteps = []int{60, 300, 900, 1800, 3600, 3 * 3600, 6 * 3600, 12 * 3600, 86400, 7 * 86400}

// autoBucket picks the smallest step that keeps the series at <= 72 points.
func autoBucket(span time.Duration) int {
	for _, s := range bucketSteps {
		if span/(time.Duration(s)*time.Second) <= 72 {
			return s
		}
	}
	return bucketSteps[len(bucketSteps)-1]
}

func group(status smsDomain.SmsStatus) string {
	switch status {
	case smsDomain.SmsStatusFailed:
		return "failed"
	case smsDomain.SmsStatusSent, smsDomain.SmsStatusDelivered:
		return "delivered"
	default:
		return "inflight"
	}
}

func (s *Service) Summary(ctx context.Context, q SummaryQuery) (*Summary, error) {
	if q.To.IsZero() {
		q.To = s.now().UTC()
	}
	if q.From.IsZero() || !q.From.Before(q.To) {
		q.From = q.To.Add(-24 * time.Hour)
	}
	span := q.To.Sub(q.From)
	if q.BucketSec <= 0 {
		q.BucketSec = autoBucket(span)
	}
	step := time.Duration(q.BucketSec) * time.Second
	if span/step > 2000 { // guard against absurd series sizes
		step = span / 2000
		q.BucketSec = int(step / time.Second)
	}
	if q.HeatmapDays <= 0 || q.HeatmapDays > 90 {
		q.HeatmapDays = 30
	}
	// Second precision keeps concurrent dashboards on the same cache entry. "to" is
	// rounded up so messages from the current second are never cut off.
	q.From = q.From.Truncate(time.Second)
	if t := q.To.Truncate(time.Second); !t.Equal(q.To) {
		q.To = t.Add(time.Second)
	}
	key := fmt.Sprintf("summary|%d|%d|%d|%d|%d", q.From.Unix(), q.To.Unix(), q.BucketSec, q.TZOffsetMin, q.HeatmapDays)
	return cached(s, key, func() (*Summary, error) { return s.summary(ctx, q, step, span) })
}

func (s *Service) summary(ctx context.Context, q SummaryQuery, step, span time.Duration) (*Summary, error) {
	prevFrom := q.From.Add(-span)
	heatFrom := q.To.Add(-time.Duration(q.HeatmapDays) * 24 * time.Hour)
	// Only the window that can matter: previous period or heatmap, whichever reaches further back.
	all, err := s.sms.MessagesBetween(ctx, minTime(prevFrom, heatFrom), q.To)
	if err != nil {
		return nil, err
	}

	out := &Summary{
		Range:       Range{From: q.From, To: q.To, BucketSec: q.BucketSec},
		Scanned:     len(all),
		HeatmapDays: q.HeatmapDays,
	}

	// Align buckets to step boundaries so successive calls line up.
	start := q.From.Truncate(step)
	n := int(q.To.Sub(start)/step) + 1
	out.Timeseries = make([]Bucket, n)
	for i := range out.Timeseries {
		out.Timeseries[i].T = start.Add(time.Duration(i) * step)
	}

	tz := time.FixedZone("client", q.TZOffsetMin*60)

	var cur, prev []*smsDomain.SmsMessage
	errs, dest, devs, sims, rcpt := map[string]int{}, map[string]int{}, map[string]int{}, map[string]int{}, map[string]int{}

	for _, m := range all {
		t := m.CreatedAt
		switch {
		case !t.Before(q.From) && t.Before(q.To):
			cur = append(cur, m)
			if idx := int(t.Sub(start) / step); idx >= 0 && idx < n {
				switch group(m.Status) {
				case "delivered":
					out.Timeseries[idx].Delivered++
				case "failed":
					out.Timeseries[idx].Failed++
				default:
					out.Timeseries[idx].InFlight++
				}
			}
			if sig := ErrorSignature(m); sig != "" {
				errs[sig]++
			}
			dest[phone.Destination(m.Recipient)]++
			if m.DeviceID != "" {
				devs[m.DeviceID]++
			} else {
				devs["unassigned"]++
			}
			if m.SimUsed != "" {
				sims[m.SimUsed]++
			} else {
				sims["SIM "+strconv.Itoa(m.SimSlot)]++
			}
			rcpt[m.Recipient]++
		case !t.Before(prevFrom) && t.Before(q.From):
			prev = append(prev, m)
		}
		if !t.Before(heatFrom) && t.Before(q.To) {
			lt := t.In(tz)
			out.Heatmap[(int(lt.Weekday())+6)%7][lt.Hour()]++
		}
	}

	out.Totals = totals(cur)
	out.Previous = totals(prev)
	lat := latencies(cur)
	out.Latency = Latency{Samples: len(lat), Histogram: histogram(lat, 12)}
	out.Errors = top(errs, 20)
	out.Destinations = top(dest, 10)
	out.Devices = top(devs, 10)
	out.Sims = top(sims, 10)
	out.Recipients = top(rcpt, 10)

	if s.inbound != nil {
		in, err := s.inbound.InboundBetween(ctx, q.From, q.To)
		if err != nil {
			return nil, err
		}
		out.Inbound = len(in)
	}
	return out, nil
}

func totals(list []*smsDomain.SmsMessage) Totals {
	var t Totals
	t.Total = len(list)
	for _, m := range list {
		switch group(m.Status) {
		case "delivered":
			t.Delivered++
		case "failed":
			t.Failed++
		default:
			t.InFlight++
		}
		if m.Status == smsDomain.SmsStatusDelivered {
			t.Confirmed++
		}
		if m.Status == smsDomain.SmsStatusQueued {
			t.Queued++
		}
	}
	if settled := t.Delivered + t.Failed; settled > 0 {
		r := float64(t.Delivered) / float64(settled) * 100
		t.SuccessRate = &r
	}
	lat := latencies(list)
	t.P50Ms, t.P95Ms, t.P99Ms = quantile(lat, 0.5), quantile(lat, 0.95), quantile(lat, 0.99)
	return t
}

func latencies(list []*smsDomain.SmsMessage) []float64 {
	out := make([]float64, 0, len(list))
	for _, m := range list {
		if m.LatencyMs > 0 {
			out = append(out, float64(m.LatencyMs))
		}
	}
	sort.Float64s(out)
	return out
}

func quantile(sorted []float64, q float64) *float64 {
	if len(sorted) == 0 {
		return nil
	}
	pos := float64(len(sorted)-1) * q
	lo, hi := int(math.Floor(pos)), int(math.Ceil(pos))
	v := sorted[lo] + (sorted[hi]-sorted[lo])*(pos-float64(lo))
	return &v
}

// histogram buckets sorted latencies into "nice" widths (1/2/2.5/5 × 10^n).
func histogram(sorted []float64, bins int) []HistBin {
	if len(sorted) == 0 {
		return []HistBin{}
	}
	maxV := sorted[len(sorted)-1]
	raw := maxV / float64(bins)
	mag := math.Pow(10, math.Floor(math.Log10(math.Max(1, raw))))
	width := raw
	for _, f := range []float64{1, 2, 2.5, 5, 10} {
		if f*mag >= raw {
			width = f * mag
			break
		}
	}
	width = math.Max(1, width)
	count := max(1, int(math.Ceil((maxV+1)/width)))
	out := make([]HistBin, count)
	for i := range out {
		out[i] = HistBin{FromMs: int64(float64(i) * width), ToMs: int64(float64(i+1) * width)}
	}
	for _, v := range sorted {
		out[min(count-1, int(v/width))].Count++
	}
	return out
}

func top(m map[string]int, limit int) []Count {
	out := make([]Count, 0, len(m))
	for k, v := range m {
		out = append(out, Count{Key: k, Count: v})
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Count != out[j].Count {
			return out[i].Count > out[j].Count
		}
		return out[i].Key < out[j].Key
	})
	if limit > 0 && len(out) > limit {
		out = out[:limit]
	}
	return out
}

var (
	reURL  = regexp.MustCompile(`https?://[^\s"']+`)
	reHost = regexp.MustCompile(`\b\d{1,3}(\.\d{1,3}){3}(:\d+)?\b`)
	reID   = regexp.MustCompile(`sms_\w+`)
)

// ErrorSignature normalises a failure reason (URLs, IPs, message ids removed)
// so the same root cause groups together. Empty for non-failed messages.
func ErrorSignature(m *smsDomain.SmsMessage) string {
	if m.Status != smsDomain.SmsStatusFailed {
		return ""
	}
	raw := m.ErrorCode
	if raw == "" {
		raw = m.ErrorMessage
	}
	if raw == "" {
		raw = "Unknown error"
	}
	raw = reURL.ReplaceAllString(raw, "<url>")
	raw = reHost.ReplaceAllString(raw, "<host>")
	raw = reID.ReplaceAllString(raw, "<id>")
	if len(raw) > 140 {
		raw = raw[:140]
	}
	return raw
}

// InboundTime is when an inbound SMS arrived (server receipt, else device timestamp).
func InboundTime(in *webhookDomain.IncomingSmsEvent) time.Time {
	if !in.ReceivedAt.IsZero() {
		return in.ReceivedAt
	}
	return time.UnixMilli(in.Timestamp).UTC()
}

func itoa(n int) string { return strconv.Itoa(n) }

func minTime(a, b time.Time) time.Time {
	if a.Before(b) {
		return a
	}
	return b
}
