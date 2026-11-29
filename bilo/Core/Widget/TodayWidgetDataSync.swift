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

            // Advance cursor if due date is in the past
            var loopGuard = 0
            while cursor < startOfDay && loopGuard < 365 {
                loopGuard += 1
                let next: Date?
                switch bill.frequency.lowercased() {
                case "weekly":
                    next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor)
                case "yearly":
                    next = calendar.date(byAdding: .year, value: 1, to: cursor)
                default: // monthly
                    next = calendar.date(byAdding: .month, value: 1, to: cursor)
                }
                guard let n = next, n > cursor else { break }
                cursor = calendar.startOfDay(for: n)
            }

            // Project occurrences within [startOfDay, endOfDay]
            var occurrenceGuard = 0
            while cursor <= endOfDay && occurrenceGuard < 60 {
                occurrenceGuard += 1
                if cursor >= startOfDay {
                    let key = TodayWidgetSnapshot.dayKey(for: cursor, calendar: calendar)
                    results[key, default: 0] += Double(bill.amount)
                }

                let next: Date?
                switch bill.frequency.lowercased() {
                case "weekly":
                    next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor)
                case "yearly":
                    next = calendar.date(byAdding: .year, value: 1, to: cursor)
                default: // monthly
                    next = calendar.date(byAdding: .month, value: 1, to: cursor)
                }
                guard let n = next, n > cursor else { break }
                cursor = calendar.startOfDay(for: n)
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
        let today = calendar.startOfDay(for: referenceDate)
        let resolvedRule = cycleRule ?? CycleRule(startDay: preferences?.cycleStartDay ?? 1)
        let currencyCode = currencyOverride ?? preferences?.currencyCode ?? "IDR"

        // Cycle calculations for Safe-to-Spend
        let cycleStart = FinanceMonthCycle.start(containing: referenceDate, rule: resolvedRule, calendar: calendar)
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, rule: resolvedRule, calendar: calendar)
        let daysRemaining = max(calendar.dateComponents([.day], from: today, to: nextCycle).day ?? 1, 1)

        let catBudget: (FinanceCategory) -> Int = { cat in
            BudgetShiftCalculator.effectiveBudget(
                for: cat,
                shifts: shifts,
                cycleStartDate: cycleStart,
                cycleEndDate: nextCycle,
                calendar: calendar
            )
        }

        var todayExpenses = 0.0
        var totalCycleExpenses = 0.0
        for tx in transactions where tx.isRegularExpense {
            let personalAmt = tx.effectivePersonalAmount
            if tx.date >= cycleStart && tx.date < nextCycle {
                totalCycleExpenses += personalAmt
            }
            if calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                todayExpenses += personalAmt
            }
        }
        let baselineExpenses = max(totalCycleExpenses - todayExpenses, 0.0)
        let baselineCycleExpenses = Int(baselineExpenses.rounded())
        let totalBudget = categories.reduce(0) { $0 + catBudget($1) }
        // Tracked category spend for today
        let trackedCategories = categories.filter { $0.trackInSafeToSpend && catBudget($0) > 0 }
        let hasTrackedCategories = !trackedCategories.isEmpty

        let trackedCategorySpends: [TodayCategorySpend]? = hasTrackedCategories ? trackedCategories.map { cat in
            var catSpentToday = 0.0
            for tx in transactions where tx.isRegularExpense && tx.categoryName == cat.name && calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                catSpentToday += tx.effectivePersonalAmount
            }
            return TodayCategorySpend(
                name: cat.name,
                icon: cat.icon,
                colorName: cat.colorName,
                spentToday: catSpentToday,
                budget: catBudget(cat)
            )
        } : nil

        let effectiveBudget: Int
        let effectiveBaselineExpenses: Int
        let widgetSpentToday: Double

        if hasTrackedCategories {
            let trackedBudget = trackedCategories.reduce(0) { $0 + catBudget($1) }
            var trackedTodayExpenses = 0.0
            var trackedTotalCycleExpenses = 0.0
            for tx in transactions where tx.isRegularExpense && trackedCategories.contains(where: { $0.name == tx.categoryName }) {
                let personalAmt = tx.effectivePersonalAmount
                if tx.date >= cycleStart && tx.date < nextCycle {
                    trackedTotalCycleExpenses += personalAmt
                }
                if calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                    trackedTodayExpenses += personalAmt
                }
            }
            let baseline = max(trackedTotalCycleExpenses - trackedTodayExpenses, 0.0)
            effectiveBaselineExpenses = Int(baseline.rounded())
            effectiveBudget = trackedBudget
            widgetSpentToday = trackedTodayExpenses
        } else {
            effectiveBaselineExpenses = baselineCycleExpenses
            effectiveBudget = totalBudget
            widgetSpentToday = todayExpenses
        }

        let safePerDay = Double(max(effectiveBudget - effectiveBaselineExpenses, 0) / daysRemaining)

        // Build 14-day upcoming daily expenses lookup
        let projectedBills = Self.projectBillAmounts(bills: bills, from: referenceDate, days: 14, calendar: calendar)

        var upcomingDailyExpenses: [String: Double] = [:]
        var upcomingDailyBills: [String: Double] = [:]

        let todayKey = TodayWidgetSnapshot.dayKey(for: today, calendar: calendar)
        upcomingDailyExpenses[todayKey] = widgetSpentToday
        upcomingDailyBills[todayKey] = 0

        for offset in 1...14 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = TodayWidgetSnapshot.dayKey(for: day, calendar: calendar)

            var dayTxTotal = 0.0
            for tx in transactions where tx.isRegularExpense && calendar.isDate(tx.date, inSameDayAs: day) {
                let personalAmt = tx.effectivePersonalAmount
                if hasTrackedCategories {
                    if trackedCategories.contains(where: { $0.name == tx.categoryName }) {
                        dayTxTotal += personalAmt
                    }
                } else {
                    dayTxTotal += personalAmt
                }
            }

            let billTotal = hasTrackedCategories ? 0.0 : (projectedBills[dayKey] ?? 0)
            upcomingDailyExpenses[dayKey] = dayTxTotal + billTotal
            upcomingDailyBills[dayKey] = billTotal
        }

        let snapshot = TodayWidgetSnapshot(
            spentToday: widgetSpentToday,
            safePerDay: safePerDay,
            currencyCode: currencyCode,
            date: referenceDate,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            totalBudget: effectiveBudget,
            cycleExpenses: effectiveBaselineExpenses,
            cycleStartDay: resolvedRule.startDay,
            cycleWeekendRule: resolvedRule.weekendRule,
            cycleOverrides: resolvedRule.overrides.isEmpty ? nil : resolvedRule.overrides,
            upcomingDailyExpenses: upcomingDailyExpenses,
            upcomingDailyBills: upcomingDailyBills,
            trackedCategories: trackedCategorySpends
        )
        saveSnapshot(snapshot)
    }

    public func update(from context: ModelContext) {
        let preferences = (try? context.fetch(FetchDescriptor<FinancePreferences>()))?.first
        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? []

        let activeId = UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWs = WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeId)

        let allCategories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let categories = allCategories.filter { activeWs?.matches(workspaceId: $0.workspaceId) ?? true }

        let allTransactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let transactions = allTransactions.filter { activeWs?.matches(workspaceId: $0.workspaceId) ?? true }

        let allBills = (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? []
        let bills = allBills.filter { activeWs?.matches(workspaceId: $0.workspaceId) ?? true }

        let allShifts = (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? []
        let shifts = allShifts.filter { activeWs?.matches(workspaceId: $0.workspaceId) ?? true }

        let fallbackStartDay = preferences?.cycleStartDay ?? 1
        let cycleRule = activeWs?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)

        update(
            transactions: transactions,
            categories: categories,
            bills: bills,
            preferences: preferences,
            cycleRule: cycleRule,
            currencyOverride: activeWs?.currencyCode,
            workspaceColorName: activeWs?.colorName,
            workspaceId: activeWs?.id,
            shifts: shifts
        )
    }
}
