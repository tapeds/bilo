import Foundation
import SwiftData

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

enum NetWorthTrend {
    case flat
    case up
    case down
}

struct NetWorthHistoryCalculator {
    static func calculateDailyNetWorth(
        currentTotalAssets: Int,
        cycleStart: Date,
        transactions: [FinanceTransaction],
        asOf: Date = .now,
        calendar: Calendar = .current
    ) -> [Int] {
        let start = calendar.startOfDay(for: cycleStart)
        let end = calendar.startOfDay(for: asOf)
        let dayCount = max(calendar.dateComponents([.day], from: start, to: end).day ?? 0, 0) + 1

        var dailyDelta = Array(repeating: 0, count: dayCount)
        for tx in transactions {
            let txDay = calendar.startOfDay(for: tx.date)
            let offset = calendar.dateComponents([.day], from: start, to: txDay).day ?? 0
            if offset >= 0 && offset < dayCount {
                let amount = tx.amount.roundedInt
                if tx.type == "Income" || tx.type == "Reimbursement" {
                    dailyDelta[offset] += amount
                } else if tx.type == "Expense" {
                    dailyDelta[offset] -= amount
                }
            }
        }

        let totalCycleDelta = dailyDelta.reduce(0, +)
        let startingNetWorth = currentTotalAssets - totalCycleDelta

        var running = startingNetWorth
        var history: [Int] = []
        history.reserveCapacity(dayCount)
        for delta in dailyDelta {
            running += delta
            history.append(running)
        }
        return history
    }

    static func trend(for history: [Int]) -> NetWorthTrend {
        guard let first = history.first, let last = history.last else { return .flat }
        if last > first {
            return .up
        } else if last < first {
            return .down
        } else {
            return .flat
        }
    }
}
