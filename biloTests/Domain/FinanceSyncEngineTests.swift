import Testing
@testable import bilo
import Foundation
import SwiftData

private final class InMemoryCreditNotificationAdapter: CreditNotificationScheduling {
    var pendingIds: [String] = []
    var removedIds: [String] = []
    var scheduled: [ScheduledCreditNotification] = []

    func pendingRequestIdentifiers(completion: @escaping ([String]) -> Void) {
        completion(pendingIds)
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        removedIds.append(contentsOf: identifiers)
        pendingIds.removeAll { identifiers.contains($0) }
    }

    func add(_ notification: ScheduledCreditNotification) {
        scheduled.append(notification)
        pendingIds.append(notification.id)
    }
}

@MainActor
struct FinanceSyncEngineTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(schema: FinanceSchema.schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: FinanceSchema.schema, configurations: [config])
    }

    @Test func creditRemindersScheduleSevenDaysThroughDueDateAndClearStaleOnly() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let chargeDate = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12)))
        let referenceDate = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 8)))

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let card = FinanceAccount(
            name: "BCA Visa",
            kind: "Credit",
            balance: -500_000,
            workspaceId: ws.id,
            creditLimit: 5_000_000,
            statementDay: 15,
            dueDay: 25
        )
        let charge = FinanceTransaction(
            title: "Groceries",
            amount: 500_000,
            type: "Expense",
            accountName: "BCA Visa",
            categoryName: "Food",
            date: chargeDate,
            workspaceId: ws.id,
            isCreditCharge: true
        )

        let adapter = InMemoryCreditNotificationAdapter()
        adapter.pendingIds = ["bilo.credit.OldCard.3d", "other.app.notification"]

        CreditNotificationManager.rescheduleReminders(
            accounts: [card],
            transactions: [charge],
            workspaces: [ws],
            preferences: FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"),
            referenceDate: referenceDate,
            calendar: calendar,
            scheduler: adapter
        )

        #expect(adapter.removedIds == ["bilo.credit.OldCard.3d"])
        #expect(adapter.pendingIds.contains("other.app.notification"))

        #expect(adapter.scheduled.count == 8)
        #expect(adapter.scheduled.first?.id == "bilo.credit.BCA_Visa.7d")
        #expect(adapter.scheduled.first?.title == "BCA Visa due in 7 days")
        #expect(adapter.scheduled.last?.id == "bilo.credit.BCA_Visa.0d")
        #expect(adapter.scheduled.last?.title == "BCA Visa due today")
        #expect(adapter.scheduled.allSatisfy { $0.triggerComponents.hour == 9 && $0.triggerComponents.minute == 0 })
    }

    @Test func paidOffCreditCardClearsStaleRemindersAndSchedulesNone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let referenceDate = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 8)))

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let card = FinanceAccount(
            name: "Zero Card",
            kind: "Credit",
            balance: 0,
            workspaceId: ws.id,
            creditLimit: 5_000_000,
            statementDay: 15,
            dueDay: 25
        )

        let adapter = InMemoryCreditNotificationAdapter()
        adapter.pendingIds = ["bilo.credit.Zero_Card.1d"]

        CreditNotificationManager.rescheduleReminders(
            accounts: [card],
            transactions: [],
            workspaces: [ws],
            preferences: nil,
            referenceDate: referenceDate,
            calendar: calendar,
            scheduler: adapter
        )

        #expect(adapter.removedIds == ["bilo.credit.Zero_Card.1d"])
        #expect(adapter.scheduled.isEmpty)
    }

    @Test func commitAndSyncRunsSingleScopedWidgetUpdateAndReschedulesNotifications() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 10)))

        let container = try makeContainer()
        let context = container.mainContext

        let wsDefault = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsOther = FinanceWorkspace(name: "Other", currencyCode: "IDR", isDefault: false)
        let cash = FinanceAccount(name: "Cash", kind: "Cash", balance: 1_000_000, workspaceId: wsDefault.id)
        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000, workspaceId: wsDefault.id)

        context.insert(wsDefault)
        context.insert(wsOther)
        context.insert(cash)
        context.insert(food)
        context.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))
        context.insert(BudgetShift(fromCategoryName: "X", toCategoryName: "Food", amount: 500_000, date: nov10, cycleStartDate: nov10, workspaceId: wsOther.id))
        try context.save()

        var capturedSnapshots: [WorkspaceSnapshot] = []
        let notificationAdapter = InMemoryCreditNotificationAdapter()
        let engine = FinanceSyncEngine(
            widgetUpdater: { capturedSnapshots.append($0) },
            notificationScheduler: notificationAdapter
        )

        let ledger = FinanceLedger(modelContext: context) { ctx in
            engine.commitAndSync(
                ctx,
                activeWorkspaceIdString: wsDefault.id.uuidString,
                referenceDate: nov10,
                calendar: calendar
            )
        }

        ledger.recordTransaction(
            TransactionDraft(
                title: "Coffee",
                amount: 45_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food",
                date: nov10,
                workspaceId: wsDefault.id
            )
        )

        #expect(capturedSnapshots.count == 1)
        let snap = try #require(capturedSnapshots.first)
        #expect(snap.safeToSpend.spentToday == 45_000)
        #expect(snap.effectiveBudget(for: food) == 2_000_000)
        #expect(snap.netShift(for: "Food") == 0)
    }

    @Test func resetAllDataClearsPendingCreditReminders() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        context.insert(ws)
        try context.save()

        let adapter = InMemoryCreditNotificationAdapter()
        adapter.pendingIds = ["bilo.credit.BCA_Visa.3d", "bilo.credit.BCA_Visa.0d", "other.notification"]

        let ledger = FinanceLedger(modelContext: context) { ctx in
            try? ctx.save()
        }
        ledger.resetAllData(notificationScheduler: adapter)

        #expect(adapter.removedIds == ["bilo.credit.BCA_Visa.3d", "bilo.credit.BCA_Visa.0d"])
        #expect(adapter.pendingIds == ["other.notification"])
        #expect(adapter.scheduled.isEmpty)
    }
}
