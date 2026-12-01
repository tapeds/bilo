import AppIntents
import Foundation

struct LogTransactionIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Transaction"
    static var description = IntentDescription("Opens Bilo directly to log a new transaction.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.openAddTransaction()
        return .result()
    }
}

struct CreateExpenseFromNotificationIntent: AppIntent {
    static var title: LocalizedStringResource = "Create Expense from Notification"
    static var description = IntentDescription("Filters a transaction notification body and creates a draft in Bilo to review.")
    static var openAppWhenRun: Bool = false

    @Parameter(
        title: "Notification Body",
        description: "Pass the notification body text (e.g. 'You spent IDR 33,000.00 at Miscellaneous.')."
    )
    var notificationBody: String

    @Parameter(
        title: "Notification Source",
        description: "Optional app name or notification title (e.g. 'myBCA', 'Gojek', or 'Food')."
    )
    var notificationSource: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Create draft from \(\.$notificationBody)") {
            \.$notificationSource
        }
    }

    init() {}

    init(notificationBody: String, notificationSource: String? = nil) {
        self.notificationBody = notificationBody
        self.notificationSource = notificationSource
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let activeIdString = UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWorkspaceId = UUID(uuidString: activeIdString)

        _ = DraftExpenseStore.shared.addDraftFromNotification(
            notificationBody,
            notificationSource: notificationSource,
            date: .now,
            workspaceId: activeWorkspaceId
        )
        return .result()
    }
}

struct BiloShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogTransactionIntent(),
            phrases: [
                "Log transaction in \(.applicationName)",
                "Add transaction in \(.applicationName)",
                "Log expense in \(.applicationName)",
                "Add expense in \(.applicationName)",
                "New transaction in \(.applicationName)"
            ],
            shortTitle: "Log Transaction",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: CreateExpenseFromNotificationIntent(),
            phrases: [
                "Create expense from notification in \(.applicationName)",
                "Draft expense from notification in \(.applicationName)",
                "Parse transaction notification in \(.applicationName)"
            ],
            shortTitle: "Expense from Notification",
            systemImageName: "bell.badge.fill"
        )
    }
}
