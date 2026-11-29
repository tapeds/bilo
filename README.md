<div align="center">

# bilo

**Know what is safe to spend today.**

iPhone & iPad · iOS 17+ · SwiftUI · SwiftData

</div>

---

bilo is a native personal finance app designed around everyday clarity. Built with a quiet monochrome aesthetic and subtle ambient gradients, it strips away redundant metrics so you can see one thing at a glance: how much you can comfortably spend today without throwing off the rest of your month.

## Inside the app

| View | Purpose |
| :--- | :--- |
| **Overview** | Daily and per-category safe-to-spend limits, cycle progress, pending notification drafts, and group balances owed to you. |
| **Activity** | Full history of expenses, income, and transfers across your active workspace. |
| **Bills** | Weekly, monthly, and yearly recurring payments with a configurable upcoming lookahead window (7 days by default). |
| **Accounts** | Balances across accounts with quick balance adjustments and account-to-account transfers. |

## Features

- **Daily & category safe-to-spend** — Calculates your daily limit across a custom monthly cycle (starting on any day, such as payday), with per-category breakdowns for the categories you choose to track.
- **Budget shifting** — Cover a category overspend by borrowing from another category instead of breaking your overall monthly plan.
- **Group expense splits** — Split a shared payment equally, or assign custom amounts to specific people while splitting the remainder evenly. Track what is owed to you and settle balances in a tap.
- **Workspaces** — Keep finances separate across your default workspace and custom workspaces (such as travel or side projects), each with its own accounts, categories, bills, and splits.
- **CSV import & export** — Bring existing transactions in or export your history anytime from Settings.

## Built for iOS

- **Today's Expense widget** — A small Home Screen widget matching the app's styling that tracks today's spending against your daily safe-to-spend limit and rolls over automatically at midnight.
- **Log Transaction shortcut** — Jump straight into transaction entry from Siri, the Action button, or Back Tap.
- **Silent notification-to-draft capture** — Automate expense logging without cluttering your history:
  1. In the iOS **Shortcuts** app, create an automation triggered by a bank or payment notification.
  2. Add bilo's **Create Expense from Notification** action and pass the notification body.
  3. Parsed expenses land silently in a drafts queue on your Overview for quick review rather than auto-logging.

## Privacy

All data stays on your device using SwiftData. There is no account to create, no cloud sync, and no tracking or analytics.

## Building from source

**Requirements:** Xcode 26.1 or later · iOS 17.0 or later

```bash
git clone https://github.com/tapeds/bilo.git
open bilo/bilo.xcodeproj
```

Select the `bilo` scheme, choose a simulator or device, and press **Run** (`Cmd + R`). When building for a physical device, update the signing team and App Group identifier under **Signing & Capabilities** for both `bilo` and `biloWidget`.
