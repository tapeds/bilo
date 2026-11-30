# Bilo Project Rules

## UI & Visual Style

### No Chip/Pill Badges for Read-Only Information
- **Do not** wrap read-only status labels, counts, dates, or informational metadata in `Capsule()` / pill backgrounds or bordered chips (e.g., `"2 splits"`, `"3 days left"`, `"Fully covered"`, `"Split · 2 unpaid"`, daily expense totals, `"Now"` / `"Custom"`).
- **Do** render read-only status/info indicators as clean, flat tinted text (optionally paired with a small SF Symbol), matching the Cash flow card's `x% saved` style (`Palette.green` / `Palette.yellow` / `Palette.coral` / `Palette.accent` / `Palette.muted`, `.font(.cabin(size: 11–13, weight: .semibold))`, no pill fill or stroke).
- **Transaction rows**: Keep the title line uncluttered. Show split status inline on the subtitle line with a `·` separator (e.g., `Food · Cash · 2 unpaid` or `Food · Cash · Settled`) with only the status portion tinted.
- **Interactive controls are exempt**: Segmented controls, full-width primary CTA buttons, filter/picker menus, progress bars, and horizontal person chips in `OwedToYouBentoCard` may keep their existing pill/capsule styling.

### Clean, Uncluttered Layouts & Copy
- **No filler subtext or redundant UI**: Avoid explanatory helper subtitles (e.g., Settings row subtext, `"Total liquid assets"`, `"Deducts on due date"`), decorative card arrows/expand icons, or redundant labels (e.g., `"Default"` next to a workspace already named `"Default"`).
- **No blank gaps**: When an optional subtitle/detail is empty, omit it completely so it does not leave empty vertical space.
- **No redundant Overview data**: Do not duplicate the same metric across the hero card and bento cards; each card should show distinct, useful information.
- **Minimal empty states**: Keep empty states consistent and simple — do not add redundant CTA buttons inside empty states (e.g., `"Create first category"`).
- **Subtle animations**: Keep transitions crisp and clean without overlap or overly flashy motion.

### Typography, Color & Formatting
- **Typography**: Use the **Cabin** font family (`.font(.cabin(size:weight:))`).
- **Base aesthetic**: Monochrome dark theme (`Palette.paper`, `Palette.card`, `Palette.ink`) with subtle ambient gradients per tab and per workspace.
- **Semantic status colors**: Use static semantic colors — `Palette.green` (positive / safe / income), `Palette.yellow` (caution / off-pace / owed), `Palette.coral` (negative / over-budget / expense), and `Palette.muted` (neutral when zero or empty). Do not use accent color for pace or status indicators.
- **Category colors**: Do not offer pure white as a selectable category color (it blends in).
- **Money formatting & inputs**:
  - Compact/shortened currency must always use **`K`, `M`, `B`** (never Indonesian `rb`/`jt` suffixes), and large IDR amounts (millions) must not wrap awkwardly.
  - Use the app's custom money input control for all currency/amount inputs.

## Sheets, Forms & Interactions
- **Toolbar actions**: On standard editor/form sheets, place **Cancel** on the **top-left** and **Save / Confirm / Next** on the **top-right** using standard toolbar buttons. Full custom multi-step sheets (like Log Transaction) may keep their large bottom CTA.
- **Consistent forms**: Keep editor sheets (Transactions, Bills, Accounts, Categories) visually consistent, with the category selector first where applicable.
- **Delete actions**: Place destructive **Delete** buttons inside the item's edit sheet — do not use swipe-to-delete on cards.
- **Recurring options**: Use 3 explicit options (**Weekly / Monthly / Yearly**) rather than a boolean recurring toggle.
- **Primary actions**: Make the main action on a row/sheet prominent and easy to tap (e.g., `Settle` in group splits).

## Architecture, Platform & Domain Rules
- **No iCloud / CloudKit**: Do not add iCloud sync or paid Apple Developer capabilities. Keep persistence local with SwiftData.
- **No unnecessary SwiftData migrations**: This is a personal app; avoid adding migration scaffolding unless explicitly requested.
- **Data sync**: Keep SwiftData changes seamlessly synced across tabs and the Today widget (including automatic day-rollover refresh).
- **Widgets**: Match the app's dark palette and subtle ambient gradients, keep layout minimal (today's spend + progress bar, no extra icons/dates/tags), and always use real data.
- **iOS Shortcuts & Drafts**: Notification-triggered expense shortcuts must always save as **drafts** (never auto-insert into Activity), leave the title **empty** (do not autofill with notification body), and stay **silent** (no extra notification or feedback banner).
- **Default workspace**: Named `"Default"`, always enabled, and not editable/deletable.

## Workflow & Documentation
- **No code comments**: Express intent through clear naming, types, structure, and tests rather than comments (including `// MARK:` banners and explanatory doc comments). Only add a comment for an external, unchangeable constraint (e.g., an OS/framework quirk or spec constant like an OpenType FourCC).
- **Commits**: Use Conventional Commits (`feat:`, `fix:`, `style:`, `refactor:`, etc.).
- **Documentation**: Keep `README.md` and docs straightforward and clean, without decorative emoji/icons or fluff.
- **Verification**: Keep unit tests updated when modifying domain logic and verify builds compile cleanly.
