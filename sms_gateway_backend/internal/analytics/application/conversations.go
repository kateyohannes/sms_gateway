package application

import (
	"context"
	"errors"
	"sort"
	"strings"
	"time"

	smsDomain "sms_gateway_backend/internal/sms/domain"
	webhookDomain "sms_gateway_backend/internal/webhook/domain"
	"sms_gateway_backend/pkg/phone"
)

var ErrConversationNotFound = errors.New("conversation not found")

// Entry is one message in a thread, outbound ("out") or inbound ("in").
type Entry struct {
	ID           string    `json:"id"`
	Direction    string    `json:"direction"`
	Text         string    `json:"text"`
	At           time.Time `json:"at"`
	Status       string    `json:"status,omitempty"`
	SimSlot      int       `json:"sim_slot,omitempty"`
	SimUsed      string    `json:"sim_used,omitempty"`
	DeviceID     string    `json:"device_id,omitempty"`
	LatencyMs    int64     `json:"latency_ms,omitempty"`
	ErrorCode    string    `json:"error_code,omitempty"`
	ErrorMessage string    `json:"error_message,omitempty"`
}

type ThreadSummary struct {
	Key           string `json:"key"`
	Phone         string `json:"phone"`
	CountryCode   string `json:"country_code"`
	Country       string `json:"country"`
	Last          Entry  `json:"last"`
	Awaiting      bool   `json:"awaiting_reply"` // last message was inbound
	SentCount     int    `json:"sent_count"`
	ReceivedCount int    `json:"received_count"`
	FailedCount   int    `json:"failed_count"`
}

type ThreadCounts struct {
	All      int `json:"all"`
	Awaiting int `json:"awaiting"`
	Failed   int `json:"failed"`
}

type ConversationQuery struct {
	Q       string // number digits or message text
	Filter  string // "", "awaiting", "failed"
	Page    int
	PerPage int
}

type ConversationList struct {
	Items  []ThreadSummary `json:"items"`
	Counts ThreadCounts    `json:"counts"`
	Total  int             `json:"total"` // after filter/search, for pagination
}

type LastError struct {
	ID      string `json:"id"`
	Code    string `json:"code,omitempty"`
	Message string `json:"message,omitempty"`
}

type ThreadStats struct {
	Sent        int        `json:"sent"`
	Received    int        `json:"received"`
	Failed      int        `json:"failed"`
	SuccessRate *float64   `json:"success_rate"`
	P50Ms       *float64   `json:"p50_ms"`
	FirstAt     time.Time  `json:"first_at"`
	LastAt      time.Time  `json:"last_at"`
	Sims        []string   `json:"sims"`
	Devices     []string   `json:"devices"`
	LastError   *LastError `json:"last_error,omitempty"`
}

type Thread struct {
	Key         string      `json:"key"`
	Phone       string      `json:"phone"`
	CountryCode string      `json:"country_code"`
	Country     string      `json:"country"`
	Entries     []Entry     `json:"entries"` // oldest → newest
	Truncated   bool        `json:"truncated"`
	Stats       ThreadStats `json:"stats"`
}

type thread struct {
	phone   string
	entries []Entry
	out     []*smsDomain.SmsMessage
}

// threads groups every outbound and inbound message by subscriber key.
func (s *Service) threads(ctx context.Context) (map[string]*thread, error) {
	all, err := s.sms.AllMessages(ctx)
	if err != nil {
		return nil, err
	}
	var inbound []*webhookDomain.IncomingSmsEvent
	if s.inbound != nil {
		inbound = s.inbound.ListInbound(ctx, 0)
	}
	return buildThreads(all, inbound), nil
}

func buildThreads(all []*smsDomain.SmsMessage, inbound []*webhookDomain.IncomingSmsEvent) map[string]*thread {
	m := map[string]*thread{}
	get := func(number string) *thread {
		k := phone.Key(number)
		t := m[k]
		if t == nil {
			t = &thread{phone: number}
			m[k] = t
		}
		if strings.HasPrefix(strings.TrimSpace(number), "+") {
			t.phone = strings.TrimSpace(number) // prefer the international form
		}
		return t
	}
	for _, msg := range all {
		if phone.Key(msg.Recipient) == "" {
			continue
		}
		t := get(msg.Recipient)
		t.out = append(t.out, msg)
		t.entries = append(t.entries, Entry{
			ID: msg.ID, Direction: "out", Text: msg.Body, At: msg.CreatedAt, Status: string(msg.Status),
			SimSlot: msg.SimSlot, SimUsed: msg.SimUsed, DeviceID: msg.DeviceID, LatencyMs: msg.LatencyMs,
			ErrorCode: msg.ErrorCode, ErrorMessage: msg.ErrorMessage,
		})
	}
	for _, in := range inbound {
		if phone.Key(in.Sender) == "" {
			continue
		}
		t := get(in.Sender)
		t.entries = append(t.entries, Entry{
			ID: in.ID, Direction: "in", Text: in.Body, At: InboundTime(in), SimSlot: in.SimSlot, DeviceID: in.DeviceID,
		})
	}
	for _, t := range m {
		sort.SliceStable(t.entries, func(i, j int) bool { return t.entries[i].At.Before(t.entries[j].At) })
	}
	return m
}

// summaries returns every thread summary, newest activity first (cached per data version).
func (s *Service) summaries(ctx context.Context) ([]ThreadSummary, error) {
	return cached(s, "threads", func() ([]ThreadSummary, error) {
		m, err := s.threads(ctx)
		if err != nil {
			return nil, err
		}
		out := make([]ThreadSummary, 0, len(m))
		for k, t := range m {
			out = append(out, summarize(k, t))
		}
		sort.Slice(out, func(i, j int) bool { return out[i].Last.At.After(out[j].Last.At) })
		return out, nil
	})
}

func summarize(key string, t *thread) ThreadSummary {
	code, country := phone.Country(t.phone)
	sum := ThreadSummary{Key: key, Phone: t.phone, CountryCode: code, Country: country, Last: t.entries[len(t.entries)-1]}
	sum.Awaiting = sum.Last.Direction == "in"
	for _, e := range t.entries {
		if e.Direction == "in" {
			sum.ReceivedCount++
		} else {
			sum.SentCount++
			if e.Status == string(smsDomain.SmsStatusFailed) {
				sum.FailedCount++
			}
		}
	}
	return sum
}

// ListConversations returns thread summaries, newest activity first.
func (s *Service) ListConversations(ctx context.Context, q ConversationQuery) (*ConversationList, error) {
	sums, err := s.summaries(ctx)
	if err != nil {
		return nil, err
	}
	if q.Page <= 0 {
		q.Page = 1
	}
	if q.PerPage <= 0 || q.PerPage > 200 {
		q.PerPage = 50
	}
	needle := strings.ToLower(strings.TrimSpace(q.Q))
	digits := phone.Key(needle)

	// Text search needs message bodies, which summaries do not hold: scan threads only then.
	var textHit map[string]bool
	if needle != "" {
		m, err := s.threads(ctx)
		if err != nil {
			return nil, err
		}
		textHit = map[string]bool{}
		for k, t := range m {
			if containsText(t.entries, needle) {
				textHit[k] = true
			}
		}
	}

	out := &ConversationList{Items: []ThreadSummary{}}
	matched := make([]ThreadSummary, 0, len(sums))
	for _, sum := range sums {
		out.Counts.All++
		if sum.Awaiting {
			out.Counts.Awaiting++
		}
		if sum.FailedCount > 0 {
			out.Counts.Failed++
		}
		if q.Filter == "awaiting" && !sum.Awaiting || q.Filter == "failed" && sum.FailedCount == 0 {
			continue
		}
		if needle != "" && !(len(digits) >= 2 && strings.Contains(sum.Key+sum.Phone, digits)) && !textHit[sum.Key] {
			continue
		}
		matched = append(matched, sum)
	}
	out.Total = len(matched)
	start := (q.Page - 1) * q.PerPage
	if start < len(matched) {
		out.Items = matched[start:min(len(matched), start+q.PerPage)]
	}
	return out, nil
}

func containsText(entries []Entry, needle string) bool {
	for _, e := range entries {
		if strings.Contains(strings.ToLower(e.Text), needle) {
			return true
		}
	}
	return false
}

// GetConversation returns one thread (the newest `limit` entries) with stats.
func (s *Service) GetConversation(ctx context.Context, number string, limit int) (*Thread, error) {
	key := phone.Key(number)
	if key == "" {
		return nil, ErrConversationNotFound
	}
	// Indexed lookups for this subscriber only.
	msgs, err := s.sms.MessagesTo(ctx, key)
	if err != nil {
		return nil, err
	}
	var inbound []*webhookDomain.IncomingSmsEvent
	if s.inbound != nil {
		if inbound, err = s.inbound.InboundFrom(ctx, key); err != nil {
			return nil, err
		}
	}
	// t.out must be newest first (last-error lookup below).
	sort.SliceStable(msgs, func(i, j int) bool { return msgs[i].CreatedAt.After(msgs[j].CreatedAt) })
	t := buildThreads(msgs, inbound)[key]
	if key == "" || t == nil {
		return nil, ErrConversationNotFound
	}
	if limit <= 0 || limit > 1000 {
		limit = 200
	}
	code, country := phone.Country(t.phone)
	th := &Thread{Key: key, Phone: t.phone, CountryCode: code, Country: country, Entries: t.entries}
	if len(th.Entries) > limit {
		th.Entries = th.Entries[len(th.Entries)-limit:]
		th.Truncated = true
	}

	st := &th.Stats
	st.FirstAt = t.entries[0].At
	st.LastAt = t.entries[len(t.entries)-1].At
	sims, devs := map[string]bool{}, map[string]bool{}
	for _, e := range t.entries {
		if e.Direction == "in" {
			st.Received++
		}
	}
	tot := totals(t.out)
	st.Sent, st.Failed, st.SuccessRate, st.P50Ms = tot.Total, tot.Failed, tot.SuccessRate, tot.P50Ms
	var lastFailed *smsDomain.SmsMessage
	for _, msg := range t.out { // newest first
		sim := msg.SimUsed
		if sim == "" {
			sim = "SIM " + itoa(msg.SimSlot)
		}
		sims[sim] = true
		if msg.DeviceID != "" {
			devs[msg.DeviceID] = true
		}
		if lastFailed == nil && msg.Status == smsDomain.SmsStatusFailed {
			lastFailed = msg
		}
	}
	st.Sims, st.Devices = keys(sims), keys(devs)
	if lastFailed != nil {
		st.LastError = &LastError{ID: lastFailed.ID, Code: lastFailed.ErrorCode, Message: lastFailed.ErrorMessage}
	}
	return th, nil
}

func keys(m map[string]bool) []string {
	out := make([]string, 0, len(m))
	for k := range m {
		out = append(out, k)
	}
	sort.Strings(out)
	return out
}
