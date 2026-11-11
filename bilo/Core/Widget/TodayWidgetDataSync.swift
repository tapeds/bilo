import Foundation
import SwiftData

extension TodayWidgetDataManager {
    func update(
        transactions: [FinanceTransaction],
        categories: [FinanceCategory],
        preferences: FinancePreferences?,
        currencyOverride: String? = nil,
        workspaceColorName: String? = nil,
        workspaceId: UUID? = nil,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) {
        let today = calendar.startOfDay(for: referenceDate)
        let startDay = preferences?.cycleStartDay ?? 1
        let currencyCode = currencyOverride ?? preferences?.currencyCode ?? "IDR"

        // Cycle calculations for Safe-to-Spend
        let cycleStart = FinanceMonthCycle.start(containing: referenceDate, startDay: startDay, calendar: calendar)
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, startDay: startDay, calendar: calendar)
        let daysRemaining = max(calendar.dateComponents([.day], from: today, to: nextCycle).day ?? 1, 1)

        var todayExpenses = 0.0
        var totalCycleExpenses = 0.0
        for tx in transactions where tx.isRegularExpense {
            if tx.date >= cycleStart && tx.date < nextCycle {
                totalCycleExpenses += tx.amount
            }
            if calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                todayExpenses += tx.amount
            }
        }
        let cycleExpenses = Int(totalCycleExpenses.rounded())
        let totalBudget = categories.reduce(0) { $0 + $1.budget }
        let safePerDay = Double(max(totalBudget - cycleExpenses, 0) / daysRemaining)

        let snapshot = TodayWidgetSnapshot(
            spentToday: todayExpenses,
            safePerDay: safePerDay,
            currencyCode: currencyCode,
            date: referenceDate,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            totalBudget: totalBudget,
            cycleExpenses: cycleExpenses,
            cycleStartDay: startDay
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

        update(
            transactions: transactions,
            categories: categories,
            preferences: preferences,
            currencyOverride: activeWs?.currencyCode,
            workspaceColorName: activeWs?.colorName,
            workspaceId: activeWs?.id
        )
    }
}
