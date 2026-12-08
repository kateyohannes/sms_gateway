---
name: Nexus Terminal
colors:
  surface: '#141313'
  surface-dim: '#141313'
  surface-bright: '#3a3939'
  surface-container-lowest: '#0e0e0e'
  surface-container-low: '#1c1b1b'
  surface-container: '#201f1f'
  surface-container-high: '#2a2a2a'
  surface-container-highest: '#353434'
  on-surface: '#e5e2e1'
  on-surface-variant: '#c4c7c8'
  inverse-surface: '#e5e2e1'
  inverse-on-surface: '#313030'
  outline: '#8e9192'
  outline-variant: '#444748'
  surface-tint: '#c6c6c7'
  primary: '#ffffff'
  on-primary: '#2f3131'
  primary-container: '#e2e2e2'
  on-primary-container: '#636565'
  inverse-primary: '#5d5f5f'
  secondary: '#bec7d2'
  on-secondary: '#29313a'
  secondary-container: '#414a53'
  on-secondary-container: '#b0b9c4'
  tertiary: '#ffffff'
  on-tertiary: '#2f3131'
  tertiary-container: '#e2e2e2'
  on-tertiary-container: '#636565'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e2e2e2'
  primary-fixed-dim: '#c6c6c7'
  on-primary-fixed: '#1a1c1c'
  on-primary-fixed-variant: '#454747'
  secondary-fixed: '#dae3ee'
  secondary-fixed-dim: '#bec7d2'
  on-secondary-fixed: '#141c24'
  on-secondary-fixed-variant: '#3f4850'
  tertiary-fixed: '#e2e2e2'
  tertiary-fixed-dim: '#c6c6c7'
  on-tertiary-fixed: '#1a1c1c'
  on-tertiary-fixed-variant: '#454747'
  background: '#141313'
  on-background: '#e5e2e1'
  surface-variant: '#353434'
typography:
  headline-lg:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Inter
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
    letterSpacing: -0.01em
  body-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 18px
  mono-code:
    fontFamily: JetBrains Mono
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 20px
  mono-label:
    fontFamily: JetBrains Mono
    fontSize: 11px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.05em
rounded:
  sm: 0.125rem
  DEFAULT: 0.25rem
  md: 0.375rem
  lg: 0.5rem
  xl: 0.75rem
  full: 9999px
spacing:
  unit: 4px
  gutter: 16px
  margin-mobile: 16px
  margin-desktop: 32px
  container-max-width: 1280px
---

## Brand & Style

This design system is engineered for high-density information environments, specifically targeting developers managing SMS infrastructure. The aesthetic is "Terminal-Modern"—combining the efficiency of a command-line interface with the clarity of contemporary SaaS.

The visual narrative prioritizes utility, reliability, and precision. It employs a **Minimalist-Corporate** hybrid style with a "Dark-First" philosophy. Key characteristics include:
- **High-Information Density:** Optimized for monitoring real-time logs and API throughput.
- **Strict Logic:** No decorative gradients or organic shapes; every element serves a functional purpose.
- **Monochromatic Core:** Use of grayscale for structural elements to let status colors (Success/Error) stand out immediately.

## Colors

The palette is strictly functional, utilizing a tiered dark background system to establish depth without shadows.

- **Background:** The foundation layer, used for the main application canvas.
- **Surface & Surface 2:** Used for card containers, sidebars, and elevated UI elements to create visual hierarchy.
- **Primary/Secondary:** White is reserved for high-priority actions and headings. Gray (#8B949E) is used for secondary metadata and disabled states.
- **Status Colors:** These are the only vibrant elements in the UI, used sparingly for status pips, log levels, and critical alerts to ensure maximum "glanceability."

## Typography

This system utilizes two distinct typefaces to separate interface navigation from technical data.

- **Inter:** Used for all standard UI elements, buttons, and settings. It provides high legibility at small sizes.
- **JetBrains Mono:** Used for API keys, SMS payloads, log entries, and status labels. This distinguishes "data" from "interface."

Large headlines should be avoided to preserve vertical space; use `headline-md` for primary section titles. All monospaced labels should be set in uppercase with slight letter-spacing for a "technical readout" feel.

## Layout & Spacing

The layout follows a **Fluid Grid** model with a base-4 vertical rhythm. 

- **Structure:** Use a 12-column grid for desktop and a single column for mobile.
- **Rhythm:** Use 8px (2 units) for tight groupings (label to input) and 24px (6 units) for section spacing.
- **Log Views:** Log streams should ignore standard container margins to provide an "edge-to-edge" technical feel, maximizing the character count visible per line.
- **Mobile Reflow:** In mobile view, sidebars transform into a bottom-anchored navigation bar or a hidden drawer to prioritize the data display area.

## Elevation & Depth

Elevation is communicated through **Tonal Layering** and **Borders**, rather than shadows. This maintains a flat, performant, and "engineered" look.

- **Level 0 (Background):** #0B0D10.
- **Level 1 (Cards/Sidebar):** #12161B with a 1px solid border of #242A31.
- **Level 2 (Modals/Overlays):** #181D23 with a 1px solid border of #242A31.

Interactive states (hover/active) should be indicated by shifting the background color up one level or increasing the border brightness, never by adding a shadow.

## Shapes

The design uses a **Soft** shape language. While the tone is professional and rigid, subtle rounding prevents the UI from feeling dated or overly aggressive.

- **Standard Elements:** 4px (0.25rem) radius for buttons, inputs, and cards.
- **Status Pips:** Use 100% rounding (circles) for status indicators to contrast against the rectangular grid.
- **Tags/Chips:** 4px radius, matching the button style but with smaller padding and monospaced text.

## Components

### Buttons
- **Primary:** Background #FFFFFF, Text #0B0D10. No border.
- **Secondary:** Background #181D23, Border #242A31, Text #FFFFFF.
- **Ghost:** No background, Text #8B949E, becomes #FFFFFF on hover.

### Inputs
- Background #0B0D10, Border #242A31, Text #FFFFFF.
- Focus state: Border color changes to #58A6FF (Info) with no outer glow.
- Use monospaced font for inputs containing keys, phone numbers, or code snippets.

### Log Entries (The "Terminal" View)
- Use #12161B background.
- Each line uses `mono-code` typography.
- Prefix each line with a timestamp in #8B949E and a colored status pip (Success/Error/Info).

### Status Indicators
- Small 6px circles.
- Pulse animation allowed only for "Connecting" or "Sending" states.
- Static colors for "Sent", "Failed", and "Queued".

### Cards
- Background #12161B, Border 1px solid #242A31.
- No shadows.
- Header area of cards should have a subtle #181D23 background to separate title from content.