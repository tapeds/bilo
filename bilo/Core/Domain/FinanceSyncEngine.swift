import Foundation
import SwiftData

struct FinanceSyncEngine {
    static let shared = FinanceSyncEngine()

    let widgetUpdater: (WorkspaceSnapshot) -> Void
    let widgetResetter: () -> Void
    let draftClearer: @MainActor () -> Void
    let notificationScheduler: CreditNotificationScheduling
    let userDefaults: UserDefaults

    init(
        widgetUpdater: @escaping (WorkspaceSnapshot) -> Void = { TodayWidgetDataManager.shared.update(from: $0) },
        widgetResetter: @escaping () -> Void = { TodayWidgetDataManager.shared.saveSnapshot(.zeroState) },
        draftClearer: @escaping @MainActor () -> Void = { DraftExpenseStore.shared.clearAll() },
        notificationScheduler: CreditNotificationScheduling = LiveCreditNotificationAdapter(),
        userDefaults: UserDefaults = .standard
    ) {
        self.widgetUpdater = widgetUpdater
        self.widgetResetter = widgetResetter
        self.draftClearer = draftClearer
        self.notificationScheduler = notificationScheduler
        self.userDefaults = userDefaults
    }

    func commitAndSync(
        _ modelContext: ModelContext,
        activeWorkspaceIdString: String? = nil,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) {
        do {
            try modelContext.save()
        } catch {
            print("Failed to save ModelContext: \(error)")
        }

        let snapshot = WorkspaceSnapshot.fetch(
            from: modelContext,
            activeWorkspaceIdString: activeWorkspaceIdString,
            referenceDate: referenceDate,
            calendar: calendar
        )
        widgetUpdater(snapshot)
        CreditNotificationManager.rescheduleReminders(
            from: modelContext,
            referenceDate: referenceDate,
            calendar: calendar,
            scheduler: notificationScheduler
        )
    }

    func refreshWidget(from snapshot: WorkspaceSnapshot) {
        widgetUpdater(snapshot)
    }

    func refreshWidget(
        from modelContext: ModelContext,
        activeWorkspaceIdString: String? = nil,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) {
        let snapshot = WorkspaceSnapshot.fetch(
            from: modelContext,
            activeWorkspaceIdString: activeWorkspaceIdString,
            referenceDate: referenceDate,
            calendar: calendar
        )
        widgetUpdater(snapshot)
    }

    @MainActor
    func handleFactoryReset(
        defaultWorkspaceId: UUID,
        in modelContext: ModelContext,
        notificationScheduler: CreditNotificationScheduling? = nil
    ) {
        userDefaults.set(defaultWorkspaceId.uuidString, forKey: WorkspaceManager.activeWorkspaceKey)
        userDefaults.set(UpcomingBillsWindow.defaultDays, forKey: UpcomingBillsWindow.storageKey)
        userDefaults.set(false, forKey: OnboardingStorage.completedKey)
        do {
            try modelContext.save()
        } catch {
            print("Failed to save ModelContext during reset: \(error)")
        }
        widgetResetter()
        draftClearer()
        CreditNotificationManager.rescheduleReminders(
            accounts: [],
            transactions: [],
            workspaces: [],
            preferences: nil,
            scheduler: notificationScheduler ?? self.notificationScheduler
        )
    }

    @MainActor
    func handleLifecycleRefresh(
        in modelContext: ModelContext,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) {
        let ledger = FinanceLedger(modelContext: modelContext) { ctx in
            self.commitAndSync(ctx, referenceDate: referenceDate, calendar: calendar)
        }
        ledger.syncDueBills(asOf: referenceDate, calendar: calendar)

        let snapshot = WorkspaceSnapshot.fetch(
            from: modelContext,
            referenceDate: referenceDate,
            calendar: calendar
        )
        widgetUpdater(snapshot)
        CreditNotificationManager.rescheduleReminders(
            from: modelContext,
            referenceDate: referenceDate,
            calendar: calendar,
            scheduler: notificationScheduler
        )
    }
}
