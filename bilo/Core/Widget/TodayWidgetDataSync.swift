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

        // Today's total expense
        let todayExpenses = transactions
            .filter {
                $0.type == "Expense"
                    && $0.title != "Balance adjustment"
                    && $0.title != "Initial balance"
                    && calendar.isDate($0.date, inSameDayAs: referenceDate)
            }
            .reduce(0.0) { $0 + $1.amount }

        // Cycle calculations for Safe-to-Spend
        let cycleStart = FinanceMonthCycle.start(containing: referenceDate, startDay: startDay, calendar: calendar)
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, startDay: startDay, calendar: calendar)
        let daysRemaining = max(calendar.dateComponents([.day], from: today, to: nextCycle).day ?? 1, 1)

        let cycleTransactions = transactions.filter {
            FinanceMonthCycle.contains($0.date, cycleStarting: cycleStart, startDay: startDay, calendar: calendar)
        }
        let cycleExpenses = Int(cycleTransactions.filter {
            $0.type == "Expense"
                && $0.title != "Balance adjustment"
                && $0.title != "Initial balance"
        }.reduce(0.0) { $0 + $1.amount }.rounded())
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
        let descriptorPref = FetchDescriptor<FinancePreferences>()
        let preferences = (try? context.fetch(descriptorPref))?.first
        let descriptorWs = FetchDescriptor<FinanceWorkspace>()
        let workspaces = (try? context.fetch(descriptorWs)) ?? []

        let activeId = UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWs = WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeId)

        let descriptorCat = FetchDescriptor<FinanceCategory>()
        let allCategories = (try? context.fetch(descriptorCat)) ?? []
        let categories = allCategories.filter { cat in
            if let activeWs {
                return cat.workspaceId == activeWs.id || (cat.workspaceId == nil && activeWs.isDefault)
            }
            return true
        }

        let descriptorTx = FetchDescriptor<FinanceTransaction>()
        let allTransactions = (try? context.fetch(descriptorTx)) ?? []
        let transactions = allTransactions.filter { tx in
            if let activeWs {
                return tx.workspaceId == activeWs.id || (tx.workspaceId == nil && activeWs.isDefault)
            }
            return true
        }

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
