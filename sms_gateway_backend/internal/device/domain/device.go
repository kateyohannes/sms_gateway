package domain

import (
	"fmt"
	"time"
)

type DeviceStatus string

const (
	DeviceStatusOnline  DeviceStatus = "ONLINE"
	DeviceStatusOffline DeviceStatus = "OFFLINE"
	DeviceStatusBusy    DeviceStatus = "BUSY"
)

type SimInfo struct {
	SlotIndex   int    `json:"slot_index"`
	CarrierName string `json:"carrier_name"`
	PhoneNumber string `json:"phone_number,omitempty"`
	IsDefault   bool   `json:"is_default"`
	IsActive    *bool  `json:"is_active,omitempty"`
}

// Active returns true unless IsActive is explicitly set to false.
func (s SimInfo) Active() bool {
	if s.IsActive == nil {
		return true
	}
	return *s.IsActive
}

type Device struct {
	ID             string       `json:"id"`
	Name           string       `json:"name"`
	IPAddress      string       `json:"ip_address"`
	Port           int          `json:"port"`
	Status         DeviceStatus `json:"status"`
	BatteryLevel   int          `json:"battery_level"`
	SignalStrength string       `json:"signal_strength"`
	SimSlots       []SimInfo    `json:"sim_slots"`
	ActiveSimCount int          `json:"active_sim_count"`
	UptimeSec      int64        `json:"uptime_sec"`
	LastHeartbeat  time.Time    `json:"last_heartbeat"`
	CreatedAt      time.Time    `json:"created_at"`
	UpdatedAt      time.Time    `json:"updated_at"`
	// Enrolled is true while the device holds a valid device token.
	Enrolled   bool       `json:"enrolled"`
	EnrolledAt *time.Time `json:"enrolled_at,omitempty"`
	// TokenHash is the sha256 of the device token (never serialized).
	TokenHash string `json:"-"`
}

func (d *Device) GetBaseURL() string {
	port := d.Port
	if port <= 0 {
		port = 8080
	}
	return fmt.Sprintf("http://%s:%d", d.IPAddress, port)
}
