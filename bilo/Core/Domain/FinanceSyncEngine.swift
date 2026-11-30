import Foundation
import SwiftData

struct FinanceSyncEngine {
    static let shared = FinanceSyncEngine()

    let widgetUpdater: (WorkspaceSnapshot) -> Void
    let notificationScheduler: CreditNotificationScheduling

    init(
        widgetUpdater: @escaping (WorkspaceSnapshot) -> Void = { TodayWidgetDataManager.shared.update(from: $0) },
        notificationScheduler: CreditNotificationScheduling = LiveCreditNotificationAdapter()
    ) {
        self.widgetUpdater = widgetUpdater
        self.notificationScheduler = notificationScheduler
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
