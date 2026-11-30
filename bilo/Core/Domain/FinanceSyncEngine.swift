import Foundation
import SwiftData

/// Deep post-mutation & lifecycle sync module.
/// Owns persistence commit, scoped Today Widget snapshot refresh, and credit due reminder scheduling
/// behind injectable seams for testability.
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

    /// Commits pending SwiftData mutations and runs a single scoped widget + notification refresh.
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

    /// Refreshes the Today Widget from an already-computed `WorkspaceSnapshot`
    /// (used for non-write UI events like switching workspaces or cycle settings).
    func refreshWidget(from snapshot: WorkspaceSnapshot) {
        widgetUpdater(snapshot)
    }

    /// Refreshes reminders and widget snapshot on app foreground or day rollover.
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
