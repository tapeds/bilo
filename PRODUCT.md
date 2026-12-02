# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Primary user is the author using bilo daily on iPhone to stay on top of personal spending, recurring bills, accounts, and shared expenses in Indonesian Rupiah (IDR). Secondary audience is developers or individuals who build the open-source app from source via Xcode; there is no planned App Store distribution.

## Product Purpose

bilo answers one everyday question at a glance: **how much is safe to spend today** without throwing off the rest of the monthly budget cycle. It strips away redundant metrics and manual logging friction so daily spending decisions take seconds rather than spreadsheet sessions.

Success means checking Overview or the Home Screen widget before a purchase and immediately trusting the number, while keeping transaction capture effortless enough to sustain every day.

## Positioning

bilo turns a custom payday-anchored monthly cycle, upcoming recurring bills, and tracked category budgets into a single daily safe-to-spend figure — paired with silent, notification-triggered iOS Shortcuts capture into a reviewable drafts queue and strictly local-only SwiftData storage with zero accounts, cloud sync, or tracking.

## Operating Context

- **Device priority:** iPhone-first, with iPad supported opportunistically.
- **Currency & scale:** Primarily Indonesian Rupiah (IDR), routinely handling million-scale figures; compact currency formatting always uses `K`, `M`, `B` (never `rb` or `jt`).
- **Daily rituals:**
  - Quick glances at the Home Screen Today's Expense widget (which rolls over automatically at midnight) and the Overview tab.
  - Fast manual entry via the in-app Log Transaction flow or the iOS Shortcut (Siri, Action Button, or Back Tap).
  - Automated capture from bank/payment notifications via iOS Shortcuts (**Create Expense from Notification**, with an in-app setup guide in Settings), landing silently in the Overview drafts queue with an empty title and auto-selected category and account from the notification source for quick human review rather than auto-logging into Activity.
- **Cycle rhythm:** Custom monthly cycle starting on any day (such as payday), with per-cycle overrides and category budget shifting when an overspend needs to be covered from another category.

## Capabilities and Constraints

- **Core surfaces:** Four primary tabs — **Overview** (daily & per-category safe-to-spend, cycle progress, pending drafts, owed group splits), **Activity** (expenses, income, transfers), **Bills** (Weekly / Monthly / Yearly recurring payments with configurable lookahead), and **Accounts** (balances, quick adjustments, transfers, and credit account tracking/repayment) — plus an interactive **Onboarding** setup flow, **Settings** (including the Notification Shortcut setup guide), Budgets/Categories, Splits, and the Today's Expense widget.
- **Workspaces:** Multiple isolated workspaces (e.g., travel, side projects) alongside a permanent `"Default"` workspace that is always enabled and cannot be edited or deleted.
- **Group expense splits:** Equal splits or custom per-person amounts with automatic remainder splitting, owed-balance tracking, and one-tap settlement.
- **Portability:** Full JSON backup and restore from Settings (also available during onboarding).
- **Platform & persistence constraints:**
  - Native iOS 17+ using SwiftUI, SwiftData, WidgetKit, and App Intents.
  - Strictly local-only persistence: no iCloud / CloudKit, no paid Apple Developer capabilities, no user accounts, and no analytics or telemetry.
  - Personal-app persistence policy: avoid unnecessary SwiftData migration scaffolding unless explicitly requested.
  - Seamless state sync across tabs and the Today widget, including automatic midnight day-rollover refresh.
- **Distribution constraint:** Open-source build-from-source via Xcode (`github.com/tapeds/bilo`); no App Store release planned.

## Brand Commitments

- **Name:** `bilo` (lowercase).
- **Voice:** Calm, concise, matter-of-fact UX copy with no filler subtext, redundant labels, decorative clutter, or gamification.
- **Binding project rules:** Documented in [AGENTS.md](AGENTS.md) (dark monochrome base with subtle ambient gradients, Cabin typography, static semantic status colors, flat tinted text rather than read-only pill/chip badges, consistent sheet toolbars and delete placement).

## Evidence on Hand

- Product documentation, domain glossary, and rules: [README.md](README.md), [GLOSSARY.md](GLOSSARY.md), [AGENTS.md](AGENTS.md).
- App icon asset: `AppIcon.icon`.
- Working native SwiftUI/SwiftData codebase (`bilo/`, `Shared/`, `biloWidget/`) and unit tests (`biloTests/`).
- **Not on hand (do not fabricate):** Public App Store listing, user testimonials, external reviews, or third-party benchmarks.

## Product Principles

1. **One clear number over many redundant metrics.** Every surface should earn its space and never repeat the same figure across cards when a distinct signal would help more.
2. **Capture without clutter.** Logging should be fast and forgiving — automated notification capture always stages silent drafts for review rather than polluting transaction history.
3. **Local-first privacy by construction.** All financial data stays on-device in SwiftData with no accounts, cloud dependency, or paid developer entitlements.
4. **Honest flexibility within a real cycle.** Paydays vary and categories occasionally overrun; support custom cycle starts, overrides, and explicit budget shifting instead of rigid month-end rules.
5. **Quiet precision in everyday use.** Keep copy, layouts, and interactions calm, scannable, and predictable — optimized for quick one-handed iPhone checks in IDR scale.
