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
    static var description = IntentDescription("Filters a transaction notification and creates a draft expense in Bilo to review.")
    static var openAppWhenRun: Bool = false

    @Parameter(
        title: "Notification Text",
        description: "The full notification text received from a banking or payment app."
    )
    var notificationText: String

    @Parameter(
        title: "Expense Name (Optional)",
        description: "Optional merchant or expense name. Leave blank to auto-detect from notification or review as a nameless draft."
    )
    var name: String?

    @Parameter(
        title: "Account Name (Optional)",
        description: "Optional account name to pre-select when reviewing the draft."
    )
    var accountName: String?

    @Parameter(
        title: "Category Name (Optional)",
        description: "Optional category name to pre-select when reviewing the draft."
    )
    var categoryName: String?

    init() {}

    init(
        notificationText: String,
        name: String? = nil,
        accountName: String? = nil,
        categoryName: String? = nil
    ) {
        self.notificationText = notificationText
        self.name = name
        self.accountName = accountName
        self.categoryName = categoryName
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let activeIdString = UserDefaults.standard.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWorkspaceId = UUID(uuidString: activeIdString)

        guard let draft = DraftExpenseStore.shared.addDraftFromNotification(
            notificationText,
            titleOverride: name,
            accountName: accountName,
            categoryName: categoryName,
            date: .now,
            workspaceId: activeWorkspaceId
        ) else {
            return .result(dialog: "Skipped: Notification is not a valid transaction.")
        }

        let formattedAmount = Int(draft.amount.rounded()).formatted(.number.locale(Locale(identifier: "id_ID")))
        if draft.title.isEmpty {
            return .result(dialog: "Saved draft expense of \(formattedAmount) for review in Bilo.")
        } else {
            return .result(dialog: "Saved draft expense '\(draft.title)' (\(formattedAmount)) for review in Bilo.")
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
