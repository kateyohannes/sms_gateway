// Package phone holds small helpers for grouping and labelling MSISDNs.
package phone

import "strings"

var callingCodes = map[string]string{
	"1": "US/CA", "7": "RU/KZ", "20": "Egypt", "27": "South Africa", "33": "France", "34": "Spain", "39": "Italy",
	"44": "United Kingdom", "49": "Germany", "61": "Australia", "81": "Japan", "86": "China", "91": "India",
	"211": "South Sudan", "212": "Morocco", "233": "Ghana", "234": "Nigeria", "249": "Sudan", "250": "Rwanda",
	"251": "Ethiopia", "252": "Somalia", "253": "Djibouti", "254": "Kenya", "255": "Tanzania", "256": "Uganda",
	"291": "Eritrea", "966": "Saudi Arabia", "971": "UAE",
}

func digits(s string) string {
	var b strings.Builder
	for _, r := range s {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	return b.String()
}

// Key identifies a subscriber regardless of "+CC" / "0" prefix formatting:
// the last 9 digits (or all digits when shorter).
func Key(number string) string {
	d := digits(number)
	if len(d) > 9 {
		return d[len(d)-9:]
	}
	return d
}

// Country returns the calling code (with "+") and country name for an
// international number, or ("", "Local / unknown") otherwise.
func Country(number string) (code, name string) {
	n := strings.TrimSpace(number)
	if !strings.HasPrefix(n, "+") {
		return "", "Local / unknown"
	}
	d := digits(n)
	for _, l := range []int{3, 2, 1} {
		if len(d) >= l {
			if c, ok := callingCodes[d[:l]]; ok {
				return "+" + d[:l], c
			}
		}
	}
	if len(d) >= 3 {
		return "+" + d[:3], "Other"
	}
	return "+" + d, "Other"
}

// Destination is a "+CC Country" label used for grouping.
func Destination(number string) string {
	code, name := Country(number)
	if code == "" {
		return name
	}
	return code + " " + name
}
