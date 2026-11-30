import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct WorkspaceSnapshotTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            FinanceCategory.self,
            FinanceAccount.self,
            FinancePreferences.self,
            FinanceTransaction.self,
            FinanceBill.self,
            FinanceWorkspace.self,
            BudgetShift.self,
            FinanceExpenseSplit.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func budgetShiftsAreStrictlyIsolatedPerWorkspace() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let nov1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10)))

        let wsA = FinanceWorkspace(name: "Default", currencyCode: "IDR", isDefault: true)
        let wsB = FinanceWorkspace(name: "Travel", currencyCode: "IDR", isDefault: false)

        let foodA = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000, workspaceId: wsA.id, trackInSafeToSpend: true)
        let shopA = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000, workspaceId: wsA.id)
        let foodB = FinanceCategory(name: "Food", icon: "fork.knife", budget: 1_500_000, workspaceId: wsB.id, trackInSafeToSpend: true)
        let shopB = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 500_000, workspaceId: wsB.id)

        let shiftA = BudgetShift(
            fromCategoryName: "Shopping",
            toCategoryName: "Food",
            amount: 400_000,
            date: nov10,
            cycleStartDate: nov1,
            workspaceId: wsA.id
        )

        let allCategories = [foodA, shopA, foodB, shopB]
        let allShifts = [shiftA]
        let prefs = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        let snapA = WorkspaceSnapshot.build(
            workspace: wsA,
            preferences: prefs,
            categories: allCategories,
            shifts: allShifts,
            referenceDate: nov10,
            calendar: calendar
        )
        let snapB = WorkspaceSnapshot.build(
            workspace: wsB,
            preferences: prefs,
            categories: allCategories,
            shifts: allShifts,
            referenceDate: nov10,
            calendar: calendar
        )

        #expect(snapA.netShift(for: "Food") == 400_000)
        #expect(snapA.netShift(for: "Shopping") == -400_000)
        #expect(snapA.effectiveBudget(for: foodA) == 2_400_000)
        #expect(snapA.effectiveBudget(for: shopA) == 600_000)
        #expect(snapA.safeToSpend.totalBudget == 2_400_000)

        #expect(snapB.netShift(for: "Food") == 0)
        #expect(snapB.netShift(for: "Shopping") == 0)
        #expect(snapB.effectiveBudget(for: foodB) == 1_500_000)
        #expect(snapB.effectiveBudget(for: shopB) == 500_000)
        #expect(snapB.safeToSpend.totalBudget == 1_500_000)
    }

    @Test func fetchFromModelContextMatchesWidgetSnapshotExactly() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let nov1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12)))

        let container = try makeContainer()
        let context = container.mainContext

        let wsDefault = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsOther = FinanceWorkspace(name: "Side", currencyCode: "IDR", isDefault: false)
        context.insert(wsDefault)
        context.insert(wsOther)
        context.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))

        context.insert(FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_100_000, workspaceId: wsDefault.id))
        context.insert(FinanceCategory(name: "Food", icon: "fork.knife", budget: 900_000, workspaceId: wsOther.id))
        context.insert(FinanceTransaction(title: "Lunch", amount: 50_000, type: "Expense", accountName: "Cash", categoryName: "Food", date: nov10, workspaceId: wsDefault.id))
        context.insert(FinanceTransaction(title: "Other Lunch", amount: 300_000, type: "Expense", accountName: "Cash", categoryName: "Food", date: nov10, workspaceId: wsOther.id))
        context.insert(BudgetShift(fromCategoryName: "Other", toCategoryName: "Food", amount: 500_000, date: nov10, cycleStartDate: nov1, workspaceId: wsOther.id))
        try context.save()

        let snapshot = WorkspaceSnapshot.fetch(
            from: context,
            activeWorkspaceIdString: wsDefault.id.uuidString,
            referenceDate: nov10,
            calendar: calendar
        )

        let widgetManager = TodayWidgetDataManager(storage: InMemoryKeyedDataStorage(), onWrite: {})
        widgetManager.update(from: snapshot)
        let widget = widgetManager.loadSnapshot(for: nov10, calendar: calendar)

        #expect(snapshot.totalBudget == 2_100_000)
        #expect(snapshot.safeToSpend.spentToday == 50_000)
        #expect(widget.spentToday == 50_000)
        #expect(widget.totalBudget == snapshot.safeToSpend.totalBudget)
        #expect(Int(widget.safePerDay) == snapshot.safeToSpend.safePerDay)
    }

    @Test func borrowedCategoryCountsAsOverBudgetWhileUnborrowedAtExactLimitStaysOnBudget() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let nov1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10)))

        let ws = FinanceWorkspace(name: "Default", currencyCode: "IDR", isDefault: true)
        let prefs = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 500_000, workspaceId: ws.id)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 500_000, workspaceId: ws.id)
        let rent = FinanceCategory(name: "Rent", icon: "house.fill", budget: 1_000_000, workspaceId: ws.id)

        let shift = BudgetShift(
            fromCategoryName: "Shopping",
            toCategoryName: "Food",
            amount: 100_000,
            date: nov10,
            cycleStartDate: nov1,
            workspaceId: ws.id
        )

        let foodTx = FinanceTransaction(title: "Dinner", amount: 600_000, type: "Expense", accountName: "Cash", categoryName: "Food", date: nov10, workspaceId: ws.id)
        let rentTx = FinanceTransaction(title: "Rent", amount: 1_000_000, type: "Expense", accountName: "Cash", categoryName: "Rent", date: nov10, workspaceId: ws.id)

        let snap = WorkspaceSnapshot.build(
            workspace: ws,
            preferences: prefs,
            transactions: [foodTx, rentTx],
            categories: [food, shopping, rent],
            shifts: [shift],
            referenceDate: nov10,
            calendar: calendar
        )

        #expect(snap.activeBudgetCount == 3)
        #expect(snap.overBudgetCount == 1)
        #expect(snap.onBudgetCount == 2)
        #expect(snap.budgetHealth == .categoryOver)
        #expect(!snap.isAtBudgetLimit)

        let shoppingOverTx = FinanceTransaction(title: "Shoes", amount: 450_000, type: "Expense", accountName: "Cash", categoryName: "Shopping", date: nov10, workspaceId: ws.id)
        let snapWithLenderOver = WorkspaceSnapshot.build(
            workspace: ws,
            preferences: prefs,
            transactions: [foodTx, rentTx, shoppingOverTx],
            categories: [food, shopping, rent],
            shifts: [shift],
            referenceDate: nov10,
            calendar: calendar
        )

        #expect(snapWithLenderOver.overBudgetCount == 2)
        #expect(snapWithLenderOver.onBudgetCount == 1)
    }

    @Test func totalBudgetAtExactLimitReportsAtLimitHealth() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10)))

        let ws = FinanceWorkspace(name: "Default", currencyCode: "IDR", isDefault: true)
        let prefs = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")
        let rent = FinanceCategory(name: "Rent", icon: "house.fill", budget: 1_000_000, workspaceId: ws.id)
        let rentTx = FinanceTransaction(title: "Rent", amount: 1_000_000, type: "Expense", accountName: "Cash", categoryName: "Rent", date: nov10, workspaceId: ws.id)

        let snap = WorkspaceSnapshot.build(
            workspace: ws,
            preferences: prefs,
            transactions: [rentTx],
            categories: [rent],
            referenceDate: nov10,
            calendar: calendar
        )

        #expect(snap.freeRemainingBudget == 0)
        #expect(snap.isAtBudgetLimit)
        #expect(!snap.isOverBudget)
        #expect(snap.overBudgetCount == 0)
        #expect(snap.onBudgetCount == 1)
        #expect(snap.budgetHealth == .atLimit)
    }
}
