# Bilo Glossary

Canonical domain and architecture terms used across `bilo`. Keep code, tests, and discussions aligned with these names.

## Architecture Modules

- **WorkspaceSnapshot** (`bilo/Core/Domain/WorkspaceSnapshot.swift`, `bilo/Core/Domain/WorkspaceReadProjections.swift`): Deep read-side module. Resolves the active workspace, scopes all SwiftData entities (`transactions`, `categories`, `accounts`, `bills`, `shifts`, `splits`), and computes cycle progress, `CycleSpendingSummary`, effective category budgets, `SafeToSpendResult`, upcoming cycle bills, `BudgetHealth`, net worth history, `topCategories`, `ActivityFeedProjection`, and `BillsCalendarProjection` in one place. Used by Overview, Activity, Bills, Accounts, Budgets, Categories, and the Today widget.
- **TransactionFormModel & OverspendAllocationPlan** (`bilo/Core/Domain/TransactionFormModel.swift`, `Shared/DomainTypes.swift`): Deep transaction-entry and overspend-allocation modules backed by raw-String domain enums (`TransactionType`, `RecurringFrequency`, `AccountKind`). Owns installment fee ↔ monthly math, transfer target fallbacks, category defaulting, validation, `TransactionDraft` construction, and greedy overspend auto-splitting for `AddTransactionSheet`, `TransactionEditorSheet`, and `CoverOverspendSheet`.
- **FinanceLedger** (`bilo/Core/Domain/FinanceLedger.swift`, `bilo/Core/Domain/Ledger/*`): Deep write-side module with modular internal extensions (`+Bills`, `+AccountsAndCategories`, `+Splits`, `+Workspaces`). Single authority for creating, updating, and deleting transactions, credit payments, recurring bills, CSV batch imports, draft confirmations, overspend evaluation, UUID foreign-key links, workspace-scoped rename cascades, workspace deletion, factory reset, and idempotent legacy UUID backfill.
- **FinanceSyncEngine** (`bilo/Core/Domain/FinanceSyncEngine.swift`): Deep post-mutation and lifecycle sync module. Commits `ModelContext`, refreshes or resets the Today widget from a scoped `WorkspaceSnapshot`, clears drafts on factory reset, and reschedules credit due reminders through injected adapter seams (`CreditNotificationScheduling`, widget updater/resetter, draft clearer).
- **AppGroupCodableStore** (`Shared/AppGroupCodableStore.swift`): Deep cross-target Codable persistence module shared by `DraftExpenseStore` and `TodayWidgetDataManager`, backed by the `KeyedDataStorage` adapter seam (`AppGroupDataStorage` in production, `InMemoryKeyedDataStorage` in tests).
- **FinanceSchema** (`bilo/Core/Persistence/FinanceSchema.swift`): Canonical list of SwiftData models shared by the app container and in-memory test containers.

## Domain Terms

- **Workspace** (`FinanceWorkspace`): Isolated financial container with its own currency, cycle rule, accounts, categories, transactions, bills, splits, and budget shifts. The `"Default"` workspace is always present and cannot be edited or deleted.
- **CycleRule** (`Shared/FinanceMonthCycle.swift`): Payday-anchored monthly cycle configuration (start day, weekend adjustment rule, and per-month start overrides).
- **Safe-to-Spend** (`SafeToSpendCalculator`): Daily spending allowance for the current cycle, anchored to prior-day baseline expenses so logging an expense today does not shift today's target.
- **BudgetShift** (`bilo/Core/Models/BudgetShift.swift`): Explicit, cycle-scoped, workspace-scoped transfer of budget allowance from a surplus category to cover an overspent category.
- **Draft Expense** (`DraftExpenseStore`): Unconfirmed expense captured silently (e.g., from bank notification iOS Shortcuts) with an empty title, held for human review before entering Activity.
- **Credit Charge / Credit Payment**: Swipes on a `"Credit"` account (`isCreditCharge == true`) adjust the credit account balance immediately but do not count toward cash-basis monthly budgets until paid off via a `"CreditPayment"` transaction.
- **Expense Split** (`FinanceExpenseSplit`): Group expense tracking the user's personal share (`effectivePersonalAmount`), other participants' owed amounts, and repayments (`"Reimbursement"`).
