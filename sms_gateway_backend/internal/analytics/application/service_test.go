package application

import (
	"context"
	"testing"
	"time"

	smsDomain "sms_gateway_backend/internal/sms/domain"
	webhookDomain "sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/phone"
)

type fakeSms []*smsDomain.SmsMessage

func (f fakeSms) AllMessages(context.Context) ([]*smsDomain.SmsMessage, error) { return f, nil }
func (f fakeSms) DataVersion() uint64                                          { return 1 }
func (f fakeSms) MessagesBetween(_ context.Context, from, to time.Time) ([]*smsDomain.SmsMessage, error) {
	var out []*smsDomain.SmsMessage
	for _, m := range f {
		if !m.CreatedAt.Before(from) && m.CreatedAt.Before(to) {
			out = append(out, m)
		}
	}
	return out, nil
}
func (f fakeSms) MessagesTo(_ context.Context, key string) ([]*smsDomain.SmsMessage, error) {
	var out []*smsDomain.SmsMessage
	for _, m := range f {
		if phone.Key(m.Recipient) == key {
			out = append(out, m)
		}
	}
	return out, nil
}

type fakeInbound []*webhookDomain.IncomingSmsEvent

func (f fakeInbound) ListInbound(context.Context, int) []*webhookDomain.IncomingSmsEvent { return f }
func (f fakeInbound) DataVersion() uint64                                                { return 1 }
func (f fakeInbound) InboundBetween(_ context.Context, from, to time.Time) ([]*webhookDomain.IncomingSmsEvent, error) {
	var out []*webhookDomain.IncomingSmsEvent
	for _, in := range f {
		if at := InboundTime(in); !at.Before(from) && at.Before(to) {
			out = append(out, in)
		}
	}
	return out, nil
}
func (f fakeInbound) InboundFrom(_ context.Context, key string) ([]*webhookDomain.IncomingSmsEvent, error) {
	var out []*webhookDomain.IncomingSmsEvent
	for _, in := range f {
		if phone.Key(in.Sender) == key {
			out = append(out, in)
		}
	}
	return out, nil
}

var now = time.Date(2026, 12, 8, 12, 0, 0, 0, time.UTC) // a Tuesday

func msg(id, to string, st smsDomain.SmsStatus, ago time.Duration, latency int64) *smsDomain.SmsMessage {
	return &smsDomain.SmsMessage{ID: id, Recipient: to, Body: "body " + id, Status: st, LatencyMs: latency, SimSlot: 1, CreatedAt: now.Add(-ago)}
}

func newSvc(out fakeSms, in fakeInbound) *Service {
	s := NewService(out, in)
	s.now = func() time.Time { return now }
	return s
}

func TestSummaryTotalsWindowsAndSeries(t *testing.T) {
	out := fakeSms{
		msg("a", "+251911000001", smsDomain.SmsStatusDelivered, 10*time.Minute, 100),
		msg("b", "+251911000001", smsDomain.SmsStatusSent, 2*time.Hour, 300),
		msg("c", "+254700000002", smsDomain.SmsStatusFailed, 3*time.Hour, 200),
		msg("d", "+254700000002", smsDomain.SmsStatusQueued, 4*time.Hour, 0),
		msg("old", "+251911000001", smsDomain.SmsStatusFailed, 30*time.Hour, 0), // previous window
		msg("ancient", "+251911000001", smsDomain.SmsStatusDelivered, 80*time.Hour, 0),
	}
	out[2].ErrorMessage = `Post "http://10.0.0.9:8080/api/v1/sms": i/o timeout`
	in := fakeInbound{{ID: "i1", Sender: "+251911000001", ReceivedAt: now.Add(-5 * time.Minute)}}

	sum, err := newSvc(out, in).Summary(context.Background(), SummaryQuery{})
	if err != nil {
		t.Fatal(err)
	}
	tt := sum.Totals
	if tt.Total != 4 || tt.Delivered != 2 || tt.Confirmed != 1 || tt.Failed != 1 || tt.InFlight != 1 || tt.Queued != 1 {
		t.Fatalf("unexpected totals %+v", tt)
	}
	if tt.SuccessRate == nil || int(*tt.SuccessRate) != 66 {
		t.Fatalf("success rate = %v, want 66.6", tt.SuccessRate)
	}
	if tt.P50Ms == nil || *tt.P50Ms != 200 {
		t.Fatalf("p50 = %v, want 200", tt.P50Ms)
	}
	if sum.Previous.Total != 1 || sum.Previous.Failed != 1 {
		t.Fatalf("previous window = %+v", sum.Previous)
	}
	if sum.Range.BucketSec != 1800 { // 24h / 72 points → 30 min
		t.Fatalf("auto bucket = %d", sum.Range.BucketSec)
	}
	var series int
	for _, b := range sum.Timeseries {
		series += b.Delivered + b.InFlight + b.Failed
	}
	if series != 4 {
		t.Fatalf("timeseries holds %d messages, want 4", series)
	}
	if sum.Inbound != 1 {
		t.Fatalf("inbound = %d", sum.Inbound)
	}
	if len(sum.Errors) != 1 || sum.Errors[0].Key != `Post "<url>": i/o timeout` {
		t.Fatalf("errors = %+v", sum.Errors)
	}
	if sum.Destinations[0].Key != "+251 Ethiopia" || sum.Destinations[0].Count != 2 {
		t.Fatalf("destinations = %+v", sum.Destinations)
	}
	// Heatmap (30 days by default) includes the previous-window message but not the 80h one? 80h < 30d → included.
	var heat int
	for _, row := range sum.Heatmap {
		for _, n := range row {
			heat += n
		}
	}
	if heat != 6 {
		t.Fatalf("heatmap total = %d, want 6", heat)
	}
}

func TestSummaryHeatmapUsesClientTimezone(t *testing.T) {
	// 23:30 UTC Monday is 02:30 Tuesday at UTC+3.
	m := &smsDomain.SmsMessage{ID: "x", Recipient: "+251911000001", Status: smsDomain.SmsStatusSent, CreatedAt: time.Date(2026, 12, 7, 23, 30, 0, 0, time.UTC)}
	sum, err := newSvc(fakeSms{m}, nil).Summary(context.Background(), SummaryQuery{TZOffsetMin: 180})
	if err != nil {
		t.Fatal(err)
	}
	if sum.Heatmap[1][2] != 1 {
		t.Fatalf("expected Tuesday 02h bucket, heatmap row Tue = %v", sum.Heatmap[1])
	}
}

func TestSummaryNoSettledMessagesHasNullRate(t *testing.T) {
	sum, _ := newSvc(fakeSms{msg("q", "+251911000001", smsDomain.SmsStatusQueued, time.Minute, 0)}, nil).Summary(context.Background(), SummaryQuery{})
	if sum.Totals.SuccessRate != nil || sum.Totals.P50Ms != nil {
		t.Fatalf("rate/latency should be null with nothing settled: %+v", sum.Totals)
	}
}

func TestConversationsMergeAndFilters(t *testing.T) {
	out := fakeSms{
		msg("o1", "+251911000001", smsDomain.SmsStatusDelivered, 3*time.Hour, 100),
		msg("o2", "+254700000002", smsDomain.SmsStatusFailed, 2*time.Hour, 0),
	}
	out[1].ErrorCode = "CARRIER_REJECTED"
	in := fakeInbound{
		// Local-format number must join the +251 thread.
		{ID: "i1", Sender: "0911000001", Body: "STOP please", ReceivedAt: now.Add(-time.Hour)},
	}
	svc := newSvc(out, in)
	ctx := context.Background()

	list, err := svc.ListConversations(ctx, ConversationQuery{})
	if err != nil {
		t.Fatal(err)
	}
	if list.Counts.All != 2 || list.Counts.Awaiting != 1 || list.Counts.Failed != 1 || list.Total != 2 {
		t.Fatalf("counts = %+v total %d", list.Counts, list.Total)
	}
	first := list.Items[0]
	if first.Phone != "+251911000001" || !first.Awaiting || first.SentCount != 1 || first.ReceivedCount != 1 || first.Last.Direction != "in" {
		t.Fatalf("first thread = %+v", first)
	}

	if l, _ := svc.ListConversations(ctx, ConversationQuery{Filter: "failed"}); l.Total != 1 || l.Items[0].Phone != "+254700000002" {
		t.Fatalf("failed filter = %+v", l)
	}
	if l, _ := svc.ListConversations(ctx, ConversationQuery{Q: "stop"}); l.Total != 1 {
		t.Fatalf("text search = %d", l.Total)
	}
	if l, _ := svc.ListConversations(ctx, ConversationQuery{Q: "2547"}); l.Total != 1 {
		t.Fatalf("number search = %d", l.Total)
	}
	if l, _ := svc.ListConversations(ctx, ConversationQuery{PerPage: 1, Page: 2}); len(l.Items) != 1 || l.Total != 2 {
		t.Fatalf("pagination = %+v", l)
	}

	th, err := svc.GetConversation(ctx, "+251 911 000 001", 0)
	if err != nil {
		t.Fatal(err)
	}
	if len(th.Entries) != 2 || th.Entries[0].ID != "o1" || th.Entries[1].ID != "i1" || th.Country != "Ethiopia" {
		t.Fatalf("thread = %+v", th)
	}
	if th.Stats.Sent != 1 || th.Stats.Received != 1 || th.Stats.SuccessRate == nil || *th.Stats.SuccessRate != 100 {
		t.Fatalf("stats = %+v", th.Stats)
	}

	th2, _ := svc.GetConversation(ctx, "+254700000002", 0)
	if th2.Stats.LastError == nil || th2.Stats.LastError.Code != "CARRIER_REJECTED" {
		t.Fatalf("last error = %+v", th2.Stats.LastError)
	}
	if th3, _ := svc.GetConversation(ctx, "+251911000001", 1); len(th3.Entries) != 1 || !th3.Truncated || th3.Entries[0].ID != "i1" {
		t.Fatalf("limit should keep newest entry: %+v", th3)
	}
	if _, err := svc.GetConversation(ctx, "+1555000000", 0); err != ErrConversationNotFound {
		t.Fatalf("expected not found, got %v", err)
	}
}
