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

    static var parameterSummary: some ParameterSummary {
        Summary("Create draft from \(\.$notificationBody)")
    }

    init() {}

    init(notificationBody: String) {
        self.notificationBody = notificationBody
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let activeIdString = UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWorkspaceId = UUID(uuidString: activeIdString)

        guard let draft = DraftExpenseStore.shared.addDraftFromNotification(
            notificationBody,
            date: .now,
            workspaceId: activeWorkspaceId
        ) else {
            return .result(dialog: "Skipped: Notification is not a valid transaction.")
        }

        let formattedAmount = Int(draft.amount.rounded()).formatted(.number.locale(Locale(identifier: "id_ID")))
        let kindLabel = draft.type.lowercased()
        if draft.title.isEmpty {
            return .result(dialog: "Saved draft \(kindLabel) of \(formattedAmount) for review in Bilo.")
        } else {
            return .result(dialog: "Saved draft \(kindLabel) '\(draft.title)' (\(formattedAmount)) for review in Bilo.")
        }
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
