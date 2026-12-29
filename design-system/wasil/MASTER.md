# WASIL Design System — Source of Truth (MASTER)

**Product:** WASIL (واصل) — Native iOS Field Sales & Visits CRM (SwiftUI + SwiftData)  
**Design Philosophy:** *Obsidian & Burnished Copper* — Swiss spatial discipline meets executive tactile hardware craftsmanship (adapted from `ui-ux-pro-max` + `ui-styling` Canvas Design System principles).  
**RTL Support:** Full Arabic (`ar`) RTL and English (`en`) LTR parity.

---

## 1. Adaptive Color Tokens (WCAG AA >= 4.5:1 Verified)

| Semantic Token | Dark Mode (`Obsidian`) | Light Mode (`Warm Alabaster`) | Role |
|---|---|---|---|
| `WASILTheme.canvas` | `#0E1013` | `#F5F3EE` | Primary page canvas |
| `WASILTheme.surface` | `#171A1F` | `#FFFFFF` | Card & elevated container surface |
| `WASILTheme.surfaceElevated` | `#21252C` | `#EFECE4` | Nested metric strips, pills, inputs |
| `WASILTheme.border` | `#2D333E` | `#DFDAD0` | Hairline structural borders |
| `WASILTheme.accent` | `#DE8A52` | `#A85524` | Primary brand copper CTA & active tab |
| `WASILTheme.accentDeep` | `#AE5B29` | `#864018` | Gradient anchor & pressed accent |
| `WASILTheme.inkPrimary` | `#F5F4F0` | `#14171C` | Headings & primary body |
| `WASILTheme.inkSecondary` | `#A6AEBC` | `#4E5563` | Subtitles & metadata |
| `WASILTheme.inkTertiary` | `#848D9C` | `#626A78` | Timestamps & subtle hints (>= 4.5:1 AA) |
| `WASILTheme.success` | `#3EC283` | `#157A4B` | Completed, Won, Accepted, WhatsApp |
| `WASILTheme.warning` | `#EEA23E` | `#A86209` | Due today, Snooze, Qualified |
| `WASILTheme.danger` | `#F06868` | `#C42F2F` | Overdue, Delete, Lost |
| `WASILTheme.info` | `#40B0C2` | `#146E7D` | Organizations, Call, Forecast |
| `WASILTheme.indigo` | `#998BF5` | `#5544BD` | Contacts, Quotes |
| `WASILTheme.plum` | `#CB7CEB` | `#8D3BA8` | Negotiation stage |

---

## 2. Spacing, Radii & Touch Discipline

- **Spacing Rhythm (`WASILSpacing`):** `xs = 4`, `sm = 8`, `md = 12`, `lg = 16`, `xl = 20`, `xxl = 24`.
- **Card Elevation:** Specular top sheen gradient border (`cardTopSheen` → `border`) + subtle 10pt drop shadow in Light Mode; clean hairline depth in Dark Mode.
- **Minimum Touch Targets:** Every interactive control meets **>= 44×44pt** (`WASILIconSize.touchTarget`) with **>= 8pt** spacing between adjacent targets.
- **Readable Measure:** `.wasilReadableWidth()` caps content at `740pt` centered on iPad/regular widths while preserving `16pt` gutters on iPhone.

---

## 3. Motion & Interaction Tokens (`WASILMotion`)

- **Press Feedback:** `WASILPressButtonStyle` (`scale: 0.975`, `opacity: 0.84`, `press` spring ~220ms) — falls back to opacity-only under `accessibilityReduceMotion`.
- **Tab Bar Scrubbing:** `WASILFloatingTabBar` (`.ultraThinMaterial` glass capsule + Field Pulse custom SwiftUI vector icons + interactive drag scrubbing + LTR physical coordinate lens + VoiceOver single-tap actions).
- **Exit Faster Than Enter:** Hide/dismiss transitions run faster (`0.18s`) than entrances (`0.30s` spring).
- **Confirmation Toasts:** `WASILToastCenter` shows frosted glass confirmation capsules with VoiceOver announcements.

---

## 4. Accessibility Standards

- Dynamic Type semantic text styles (`.title`, `.title2`, `.headline`, `.subheadline`, `.footnote`, `.caption`, `.caption2`) with `.monospacedDigit()` on all metrics/timers/currency.
- Decorative icons hidden from VoiceOver (`.accessibilityHidden(true)`); all icon-only controls labeled with `.accessibilityLabel(...)`.
- Non-premature inline form validation on numeric inputs.
