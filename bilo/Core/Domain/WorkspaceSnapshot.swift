import Foundation
import SwiftData

/// Deep read-side module that resolves workspace scoping, cycle bounds, effective category budgets
/// (including workspace-scoped `BudgetShift` adjustments), Safe-to-Spend metrics, upcoming cycle bills,
/// and net worth history in one place.
struct WorkspaceSnapshot {
    let workspace: FinanceWorkspace?
    let currencyCode: String
    let cycleRule: CycleRule
    let cycleProgress: CycleProgress
    let referenceDate: Date
    let calendar: Calendar

    let transactions: [FinanceTransaction]
    let categories: [FinanceCategory]
    let accounts: [FinanceAccount]
    let bills: [FinanceBill]
    let shifts: [BudgetShift]
    let splits: [FinanceExpenseSplit]

    let spendingSummary: CycleSpendingSummary
    let safeToSpend: SafeToSpendResult
    let totalBudget: Int
    let upcomingBillsInCycle: Int
    let activeBudgetCount: Int
    let overBudgetCount: Int
    let budgetHealth: BudgetHealth
    let totalAssets: Int
    let netWorthHistory: [Int]

    private let netShiftsByCategory: [String: Int]

    var cycleStart: Date { cycleProgress.start }
    var nextCycle: Date { cycleProgress.nextStart }
    var currentCycleMonth: CycleMonth { cycleProgress.cycleMonth }
    var cycleLength: Int { cycleProgress.length }
    var elapsedDays: Int { cycleProgress.elapsedDays }
    var daysRemainingAfterToday: Int { cycleProgress.daysAfterToday }

    var committedBudget: Int { spendingSummary.totalExpenses + upcomingBillsInCycle }
    var freeRemainingBudget: Int { totalBudget - committedBudget }
    var isOverBudget: Bool { totalBudget > 0 && freeRemainingBudget < 0 }
    var usedPercent: Int { FinanceMath.percentageInt(committedBudget, of: totalBudget) }
    var onBudgetCount: Int { max(activeBudgetCount - overBudgetCount, 0) }

    func netShift(for categoryName: String) -> Int {
        netShiftsByCategory[categoryName] ?? 0
    }

    func effectiveBudget(for category: FinanceCategory) -> Int {
        max(category.budget + netShift(for: category.name), 0)
    }

    // MARK: - Factories

    static func build(
        workspace: FinanceWorkspace?,
        preferences: FinancePreferences?,
        transactions: [FinanceTransaction] = [],
        categories: [FinanceCategory] = [],
        accounts: [FinanceAccount] = [],
        bills: [FinanceBill] = [],
        shifts: [BudgetShift] = [],
        splits: [FinanceExpenseSplit] = [],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> WorkspaceSnapshot {
        let scopedTransactions = transactions.scoped(to: workspace)
        let scopedCategories = categories.scoped(to: workspace)
        let scopedAccounts = accounts.scoped(to: workspace)
        let scopedBills = bills.scoped(to: workspace)
        let scopedShifts = shifts.scoped(to: workspace)
        let scopedSplits = splits.scoped(to: workspace)

        let cycleRule = WorkspaceManager.resolvedCycleRule(workspace: workspace, preferences: preferences)
        let currencyCode = WorkspaceManager.resolvedCurrency(workspace: workspace, preferences: preferences)
        let progress = FinanceMonthCycle.cycleProgress(asOf: referenceDate, rule: cycleRule, calendar: calendar)

        let spending = CycleSpendingSummary.compute(
            transactions: scopedTransactions,
            cycleStart: progress.start,
            cycleEnd: progress.nextStart
        )

        let safe = SafeToSpendCalculator.compute(
            transactions: scopedTransactions,
            categories: scopedCategories,
            shifts: scopedShifts,
            cycleProgress: progress,
            referenceDate: referenceDate,
            calendar: calendar
        )

        let netShifts = Self.computeNetShiftsByCategory(
            shifts: scopedShifts,
            cycleStartDate: progress.start,
            cycleEndDate: progress.nextStart,
            calendar: calendar
        )

        let totalBudget = scopedCategories.reduce(0) { $0 + $1.budget }
        let upcomingBills = Self.upcomingBillsTotal(
            bills: scopedBills,
            relativeTo: referenceDate,
            cycleEnd: progress.nextStart,
            calendar: calendar
        )

        var activeCount = 0
        var overCount = 0
        for category in scopedCategories {
            let effective = max(category.budget + (netShifts[category.name] ?? 0), 0)
            guard effective > 0 else { continue }
            activeCount += 1
            if (spending.spentByCategory[category.name] ?? 0) > effective {
                overCount += 1
            }
        }

        let health = BudgetHealth.evaluate(
            spent: spending.totalExpenses,
            upcomingBills: upcomingBills,
            budgetLimit: totalBudget,
            overBudgetCategoryCount: overCount
        )

        let totalAssets = scopedAccounts.reduce(0) { $0 + $1.balance }
        let netWorthHistory = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: totalAssets,
            cycleStart: progress.start,
            transactions: spending.cycleTransactions,
            asOf: referenceDate,
            calendar: calendar
        )

        return WorkspaceSnapshot(
            workspace: workspace,
            currencyCode: currencyCode,
            cycleRule: cycleRule,
            cycleProgress: progress,
            referenceDate: referenceDate,
            calendar: calendar,
            transactions: scopedTransactions,
            categories: scopedCategories,
            accounts: scopedAccounts,
            bills: scopedBills,
            shifts: scopedShifts,
            splits: scopedSplits,
            spendingSummary: spending,
            safeToSpend: safe,
            totalBudget: totalBudget,
            upcomingBillsInCycle: upcomingBills,
            activeBudgetCount: activeCount,
            overBudgetCount: overCount,
            budgetHealth: health,
            totalAssets: totalAssets,
            netWorthHistory: netWorthHistory,
            netShiftsByCategory: netShifts
        )
    }

    static func fetch(
        from context: ModelContext,
        activeWorkspaceIdString: String? = nil,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> WorkspaceSnapshot {
        let preferences = (try? context.fetch(FetchDescriptor<FinancePreferences>()))?.first
        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? []
        let resolvedActiveId = activeWorkspaceIdString
            ?? UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey)
            ?? ""
        let activeWorkspace = WorkspaceManager.resolveActiveWorkspace(
            from: workspaces,
            activeIdString: resolvedActiveId
        )

        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let bills = (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? []
        let shifts = (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? []
        let splits = (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>())) ?? []

        return build(
            workspace: activeWorkspace,
            preferences: preferences,
            transactions: transactions,
            categories: categories,
            accounts: accounts,
            bills: bills,
            shifts: shifts,
            splits: splits,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    // MARK: - Domain Calculations (Absorbed from BudgetShiftCalculator & BudgetCycleCard)

    /// Returns the net budget adjustment (incoming shifts minus outgoing shifts) for a category in a given cycle.
    static func netShiftAdjustment(
        for categoryName: String,
        shifts: [BudgetShift],
        cycleStartDate: Date,
        cycleEndDate: Date? = nil,
        calendar: Calendar = .current
    ) -> Int {
        let normalizedStart = calendar.startOfDay(for: cycleStartDate)
        let normalizedEnd = cycleEndDate.map { calendar.startOfDay(for: $0) }
        var net = 0
        for shift in shifts {
            let matchesCycle: Bool
            if let normalizedEnd {
                let shiftDay = calendar.startOfDay(for: shift.cycleStartDate)
                matchesCycle = shiftDay >= normalizedStart && shiftDay < normalizedEnd
            } else {
                matchesCycle = calendar.isDate(shift.cycleStartDate, inSameDayAs: cycleStartDate)
            }
            guard matchesCycle else { continue }
            if shift.toCategoryName == categoryName {
                net += shift.amount
            }
            if shift.fromCategoryName == categoryName {
                net -= shift.amount
            }
        }
        return net
    }

    /// Returns the effective cycle budget for a category: base budget + net shifts, floored at 0.
    static func effectiveBudget(
        for category: FinanceCategory,
        shifts: [BudgetShift],
        cycleStartDate: Date,
        cycleEndDate: Date? = nil,
        calendar: Calendar = .current
    ) -> Int {
        let adjustment = netShiftAdjustment(
            for: category.name,
            shifts: shifts,
            cycleStartDate: cycleStartDate,
            cycleEndDate: cycleEndDate,
            calendar: calendar
        )
        return max(category.budget + adjustment, 0)
    }

    /// Sums unpaid bill occurrences falling strictly after today and before the end of the current cycle.
    /// Bills due today or earlier are already synced into transactions by `BillSyncService`.
    static func upcomingBillsTotal(
        bills: [FinanceBill],
        relativeTo referenceDate: Date = .now,
        cycleEnd: Date,
        calendar: Calendar = .current
    ) -> Int {
        let today = calendar.startOfDay(for: referenceDate)
        let end = calendar.startOfDay(for: cycleEnd)
        guard end > today else { return 0 }

        var total = 0
        for bill in bills {
            var due = calendar.startOfDay(for: bill.dueDate)
            var guardCount = 0
            while due < end && guardCount < 16 {
                guardCount += 1
                if due > today {
                    total += bill.amount
                }
                guard let advanced = bill.nextDueDate(after: due, calendar: calendar), advanced > due else { break }
                due = calendar.startOfDay(for: advanced)
            }
        }
        return total
    }

    private static func computeNetShiftsByCategory(
        shifts: [BudgetShift],
        cycleStartDate: Date,
        cycleEndDate: Date,
        calendar: Calendar
    ) -> [String: Int] {
        let normalizedStart = calendar.startOfDay(for: cycleStartDate)
        let normalizedEnd = calendar.startOfDay(for: cycleEndDate)
        var result: [String: Int] = [:]
        for shift in shifts {
            let shiftDay = calendar.startOfDay(for: shift.cycleStartDate)
            guard shiftDay >= normalizedStart && shiftDay < normalizedEnd else { continue }
            result[shift.toCategoryName, default: 0] += shift.amount
            result[shift.fromCategoryName, default: 0] -= shift.amount
        }
        return result
    }
}
