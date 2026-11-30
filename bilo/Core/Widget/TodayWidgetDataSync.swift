import Foundation
import SwiftData

extension TodayWidgetDataManager {
    static func projectBillAmounts(
        bills: [FinanceBill],
        from referenceDate: Date,
        days: Int = 14,
        calendar: Calendar = .current
    ) -> [String: Double] {
        let startOfDay = calendar.startOfDay(for: referenceDate)
        guard let endOfDay = calendar.date(byAdding: .day, value: days, to: startOfDay) else {
            return [:]
        }

        var results: [String: Double] = [:]

        for bill in bills {
            guard bill.amount > 0 else { continue }
            var cursor = calendar.startOfDay(for: bill.dueDate)

            var loopGuard = 0
            while cursor < startOfDay && loopGuard < 365 {
                loopGuard += 1
                guard let next = bill.nextDueDate(after: cursor, calendar: calendar), next > cursor else { break }
                cursor = calendar.startOfDay(for: next)
            }

            var occurrenceGuard = 0
            while cursor <= endOfDay && occurrenceGuard < 60 {
                occurrenceGuard += 1
                if cursor >= startOfDay {
                    let key = CycleRule.dateKey(for: cursor, calendar: calendar)
                    results[key, default: 0] += Double(bill.amount)
                }

                guard let next = bill.nextDueDate(after: cursor, calendar: calendar), next > cursor else { break }
                cursor = calendar.startOfDay(for: next)
            }
        }

        return results
    }

    func update(
        transactions: [FinanceTransaction],
        categories: [FinanceCategory],
        bills: [FinanceBill] = [],
        preferences: FinancePreferences?,
        cycleRule: CycleRule? = nil,
        currencyOverride: String? = nil,
        workspaceColorName: String? = nil,
        workspaceId: UUID? = nil,
        referenceDate: Date = .now,
        calendar: Calendar = .current,
        shifts: [BudgetShift] = []
    ) {
        let resolvedRule = cycleRule ?? CycleRule(startDay: preferences?.cycleStartDay ?? 1)
        let currencyCode = currencyOverride ?? preferences?.currencyCode ?? "IDR"
        let progress = FinanceMonthCycle.cycleProgress(asOf: referenceDate, rule: resolvedRule, calendar: calendar)
        let safeResult = SafeToSpendCalculator.compute(
            transactions: transactions,
            categories: categories,
            shifts: shifts,
            cycleProgress: progress,
            referenceDate: referenceDate,
            calendar: calendar
        )
        saveWidgetSnapshot(
            transactions: transactions,
            bills: bills,
            safeResult: safeResult,
            cycleRule: resolvedRule,
            currencyCode: currencyCode,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    func update(from snapshot: WorkspaceSnapshot) {
        saveWidgetSnapshot(
            transactions: snapshot.transactions,
            bills: snapshot.bills,
            safeResult: snapshot.safeToSpend,
            cycleRule: snapshot.cycleRule,
            currencyCode: snapshot.currencyCode,
            workspaceColorName: snapshot.workspace?.colorName,
            workspaceId: snapshot.workspace?.id,
            referenceDate: snapshot.referenceDate,
            calendar: snapshot.calendar
        )
    }

    private func saveWidgetSnapshot(
        transactions: [FinanceTransaction],
        bills: [FinanceBill],
        safeResult: SafeToSpendResult,
        cycleRule: CycleRule,
        currencyCode: String,
        workspaceColorName: String?,
        workspaceId: UUID?,
        referenceDate: Date,
        calendar: Calendar
    ) {
        let today = calendar.startOfDay(for: referenceDate)
        let projectedBills = Self.projectBillAmounts(bills: bills, from: referenceDate, days: 14, calendar: calendar)

        var upcomingDailyExpenses: [String: Double] = [:]
        var upcomingDailyBills: [String: Double] = [:]

        let todayKey = CycleRule.dateKey(for: today, calendar: calendar)
        upcomingDailyExpenses[todayKey] = safeResult.spentTodayDouble
        upcomingDailyBills[todayKey] = 0

        for offset in 1...14 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = CycleRule.dateKey(for: day, calendar: calendar)

            var dayTxTotal = 0.0
            for tx in transactions where tx.isRegularExpense && calendar.isDate(tx.date, inSameDayAs: day) {
                if !safeResult.hasTrackedCategories {
                    dayTxTotal += tx.effectivePersonalAmount
                } else {
                    for (catName, catAmount) in tx.categoryExpenseContributions where safeResult.trackedCategoryNames.contains(catName) {
                        dayTxTotal += catAmount
                    }
                }
            }

            let billTotal = safeResult.hasTrackedCategories ? 0.0 : (projectedBills[dayKey] ?? 0)
            upcomingDailyExpenses[dayKey] = dayTxTotal + billTotal
            upcomingDailyBills[dayKey] = billTotal
        }

        let snapshot = TodayWidgetSnapshot(
            spentToday: safeResult.spentTodayDouble,
            safePerDay: Double(safeResult.safePerDay),
            currencyCode: currencyCode,
            date: referenceDate,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            totalBudget: safeResult.totalBudget,
            cycleExpenses: safeResult.baselineExpenses,
            cycleStartDay: cycleRule.startDay,
            cycleWeekendRule: cycleRule.weekendRule,
            cycleOverrides: cycleRule.overrides.isEmpty ? nil : cycleRule.overrides,
            upcomingDailyExpenses: upcomingDailyExpenses,
            upcomingDailyBills: upcomingDailyBills,
            trackedCategories: safeResult.trackedWidgetSpends
        )
        saveSnapshot(snapshot)
    }

    public func update(from context: ModelContext) {
        let snapshot = WorkspaceSnapshot.fetch(from: context)
        update(from: snapshot)
    }
}
