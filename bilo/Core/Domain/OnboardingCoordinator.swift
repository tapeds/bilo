import Foundation
import SwiftData

enum OnboardingStorage {
    static let completedKey = "hasCompletedOnboarding"
}

struct OnboardingCategoryDraft: Identifiable, Equatable {
    let id: UUID
    var name: String
    var icon: String
    var colorName: String
    var budget: Int
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        colorName: String,
        budget: Int = 0,
        isSelected: Bool = true
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.budget = budget
        self.isSelected = isSelected
    }
}

struct OnboardingAccountDraft: Identifiable, Equatable {
    let id: UUID
    var name: String
    var kind: String
    var balance: Int
    var colorName: String

    init(
        id: UUID = UUID(),
        name: String,
        kind: String,
        balance: Int = 0,
        colorName: String = "mint"
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.balance = balance
        self.colorName = colorName
    }
}

struct OnboardingDraft: Equatable {
    var currencyCode: String = "IDR"
    var cycleStartDay: Int = 1
    var categories: [OnboardingCategoryDraft] = Self.starterCategories
    var accounts: [OnboardingAccountDraft] = []

    static let starterCategories: [OnboardingCategoryDraft] = [
        OnboardingCategoryDraft(name: "Food & dining", icon: "fork.knife", colorName: "coral", isSelected: true),
        OnboardingCategoryDraft(name: "Transport", icon: "car.fill", colorName: "blue", isSelected: true),
        OnboardingCategoryDraft(name: "Shopping", icon: "bag.fill", colorName: "mint", isSelected: true),
        OnboardingCategoryDraft(name: "Bills & Utilities", icon: "bolt.fill", colorName: "lime", isSelected: true),
        OnboardingCategoryDraft(name: "Subscriptions", icon: "arrow.triangle.2.circlepath", colorName: "violet", isSelected: false),
        OnboardingCategoryDraft(name: "Rent", icon: "house.fill", colorName: "sky", isSelected: false),
        OnboardingCategoryDraft(name: "Others", icon: "ellipsis", colorName: "grey", isSelected: true)
    ]

    var selectedCategories: [OnboardingCategoryDraft] {
        categories.filter(\.isSelected)
    }

    var totalMonthlyBudget: Int {
        selectedCategories.reduce(0) { $0 + max($1.budget, 0) }
    }

    func cycleProgress(referenceDate: Date = .now, calendar: Calendar = .current) -> CycleProgress {
        FinanceMonthCycle.cycleProgress(
            asOf: referenceDate,
            rule: CycleRule(startDay: cycleStartDay),
            calendar: calendar
        )
    }

    func estimatedDailyAllowance(referenceDate: Date = .now, calendar: Calendar = .current) -> Int {
        let progress = cycleProgress(referenceDate: referenceDate, calendar: calendar)
        return FinanceMath.dailyAllowance(
            budget: totalMonthlyBudget,
            baselineExpenses: 0,
            daysRemaining: progress.daysRemainingInclusive
        )
    }
}

enum OnboardingCoordinator {
    static func shouldShowOnboarding(
        hasCompletedFlag: Bool,
        hasExistingData: Bool,
        isUITesting: Bool
    ) -> Bool {
        if isUITesting || hasCompletedFlag || hasExistingData {
            return false
        }
        return true
    }

    static func currencyName(for code: String) -> String {
        switch code.uppercased() {
        case "IDR": return "Indonesian Rupiah"
        case "USD": return "US Dollar"
        case "EUR": return "Euro"
        case "JPY": return "Japanese Yen"
        case "GBP": return "British Pound"
        case "SGD": return "Singapore Dollar"
        case "AUD": return "Australian Dollar"
        case "CAD": return "Canadian Dollar"
        case "CHF": return "Swiss Franc"
        case "CNY": return "Chinese Yuan"
        case "KRW": return "South Korean Won"
        case "MYR": return "Malaysian Ringgit"
        case "THB": return "Thai Baht"
        default: return code
        }
    }

    static func sampleAmounts(for code: String) -> (daily: Int, monthly: Int) {
        switch code.uppercased() {
        case "IDR": return (185_000, 4_500_000)
        case "KRW": return (55_000, 1_650_000)
        case "JPY": return (6_200, 185_000)
        case "THB": return (650, 19_500)
        case "CNY": return (280, 8_400)
        case "MYR": return (95, 2_850)
        case "SGD": return (55, 1_650)
        case "AUD": return (62, 1_850)
        case "CAD": return (58, 1_750)
        case "USD": return (45, 1_350)
        case "EUR": return (38, 1_150)
        case "CHF": return (40, 1_200)
        case "GBP": return (34, 1_000)
        default: return (45, 1_350)
        }
    }

    @MainActor
    static func commit(
        _ draft: OnboardingDraft,
        in modelContext: ModelContext,
        ledger: FinanceLedger? = nil
    ) {
        let activeLedger = ledger ?? FinanceLedger(modelContext: modelContext)
        let defaultWorkspace = WorkspaceManager.ensureDefaultWorkspace(
            in: modelContext,
            fallbackCurrency: draft.currencyCode
        )

        let clampedDay = draft.cycleStartDay.clamped(to: 1...31)
        defaultWorkspace.currencyCode = draft.currencyCode
        defaultWorkspace.cycleStartDay = clampedDay

        if let prefs = try? modelContext.fetch(FetchDescriptor<FinancePreferences>()), let first = prefs.first {
            first.currencyCode = draft.currencyCode
            first.cycleStartDay = clampedDay
        } else {
            modelContext.insert(
                FinancePreferences(
                    cycleStartDay: clampedDay,
                    currencyCode: draft.currencyCode
                )
            )
        }

        let existingCategories = ((try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? [])
            .scoped(to: defaultWorkspace)
        let existingCategoryNames = Set(existingCategories.map { $0.name.lowercased() })

        for cat in draft.selectedCategories {
            let trimmed = cat.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let existing = existingCategories.first(where: { $0.name.lowercased() == trimmed.lowercased() }) {
                if cat.budget > 0 {
                    existing.budget = cat.budget
                }
            } else if !existingCategoryNames.contains(trimmed.lowercased()) {
                let created = FinanceCategory(
                    name: trimmed,
                    icon: cat.icon,
                    budget: max(cat.budget, 0),
                    colorName: cat.colorName,
                    workspaceId: defaultWorkspace.id,
                    trackInSafeToSpend: false
                )
                modelContext.insert(created)
            }
        }

        let existingAccounts = ((try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? [])
            .scoped(to: defaultWorkspace)
        var createdAccountNames = Set(existingAccounts.map { $0.name.lowercased() })

        for acc in draft.accounts {
            let trimmed = acc.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !createdAccountNames.contains(trimmed.lowercased()) else { continue }
            createdAccountNames.insert(trimmed.lowercased())

            let account = FinanceAccount(
                name: trimmed,
                kind: acc.kind,
                balance: 0,
                colorName: acc.colorName,
                workspaceId: defaultWorkspace.id
            )
            let entityId = account.ensureEntityId()
            modelContext.insert(account)

            let effectiveInitialBalance = acc.kind == "Credit" ? -abs(acc.balance) : acc.balance
            if effectiveInitialBalance != 0 {
                let txType = effectiveInitialBalance > 0 ? "Income" : "Expense"
                let initialTx = FinanceTransaction(
                    title: "Initial balance",
                    amount: Double(abs(effectiveInitialBalance)),
                    type: txType,
                    accountName: trimmed,
                    categoryName: "",
                    date: .now,
                    workspaceId: defaultWorkspace.id,
                    isCreditCharge: account.isCreditAccount && txType == "Expense",
                    accountId: entityId
                )
                modelContext.insert(initialTx)
                FinanceLedger.applyBalanceChange(for: initialTx, accounts: [account], in: modelContext)
            }
        }

        activeLedger.commit()
    }
}
