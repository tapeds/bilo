import Foundation
import Combine
import SwiftData

struct DraftExpense: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var accountName: String
    var categoryName: String
    var date: Date
    var workspaceId: UUID?

    init(
        id: UUID = UUID(),
        title: String = "",
        amount: Double,
        accountName: String = "",
        categoryName: String = "",
        date: Date = .now,
        workspaceId: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.accountName = accountName
        self.categoryName = categoryName
        self.date = date
        self.workspaceId = workspaceId
    }
}

@MainActor
final class DraftExpenseStore: ObservableObject {
    static let shared = DraftExpenseStore()

    static let appGroupID = "group.farrell.bilo"
    static let storageKey = "bilo_draft_expenses"
    static let fileName = "bilo_draft_expenses.json"

    @Published private(set) var drafts: [DraftExpense] = []

    private var sharedFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
            .appendingPathComponent(Self.fileName)
    }

    private var suiteDefaults: UserDefaults? {
        UserDefaults(suiteName: Self.appGroupID)
    }

    init(loadInitial: Bool = true) {
        if loadInitial {
            reload()
        }
    }

    func reload() {
        let loaded = loadFromDisk()
        if drafts != loaded {
            drafts = loaded
        }
    }

    func drafts(for activeWorkspace: FinanceWorkspace?) -> [DraftExpense] {
        drafts.filter { draft in
            guard let activeWorkspace else { return true }
            if draft.workspaceId == nil {
                return true
            }
            return activeWorkspace.matches(workspaceId: draft.workspaceId)
        }
    }

    @discardableResult
    func addDraft(_ draft: DraftExpense) -> DraftExpense {
        reload()
        drafts.append(draft)
        saveToDisk(drafts)
        return draft
    }

    @discardableResult
    func addDraftFromNotification(
        _ notificationText: String,
        titleOverride: String? = nil,
        accountName: String? = nil,
        categoryName: String? = nil,
        date: Date = .now,
        workspaceId: UUID? = nil
    ) -> DraftExpense? {
        guard let parsed = NotificationTransactionParser.parse(notificationText, titleOverride: titleOverride) else {
            return nil
        }

        let resolvedAccount = accountName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCategory = categoryName?.trimmingCharacters(in: .whitespacesAndNewlines)

        let draft = DraftExpense(
            title: parsed.merchantName,
            amount: parsed.amount,
            accountName: (resolvedAccount?.isEmpty == false ? resolvedAccount : parsed.detectedAccountHint) ?? "",
            categoryName: resolvedCategory ?? "",
            date: date,
            workspaceId: workspaceId
        )
        return addDraft(draft)
    }

    func removeDraft(id: UUID) {
        reload()
        drafts.removeAll { $0.id == id }
        saveToDisk(drafts)
    }

    func clearAll() {
        drafts = []
        if let fileURL = sharedFileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        suiteDefaults?.removeObject(forKey: Self.storageKey)
        UserDefaults.standard.removeObject(forKey: Self.storageKey)
    }

    @discardableResult
    func confirmDraft(
        _ draft: DraftExpense,
        title: String,
        categoryName: String,
        accountName: String,
        workspaceId: UUID?,
        in modelContext: ModelContext
    ) -> FinanceTransaction {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalCategory = categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Food & dining"
            : categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanedTitle.isEmpty ? finalCategory : cleanedTitle
        let resolvedWorkspaceId = workspaceId ?? draft.workspaceId

        let transaction = FinanceTransaction(
            title: finalTitle,
            amount: draft.amount,
            type: "Expense",
            accountName: accountName,
            categoryName: finalCategory,
            date: draft.date,
            isRecurring: false,
            workspaceId: resolvedWorkspaceId
        )
        modelContext.insert(transaction)
        FinanceSyncCoordinator.applyBalanceChange(for: transaction, in: modelContext)
        FinanceSyncCoordinator.saveAndSync(modelContext)

        removeDraft(id: draft.id)
        return transaction
    }

    private func loadFromDisk() -> [DraftExpense] {
        if let fileURL = sharedFileURL,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([DraftExpense].self, from: data) {
            return decoded
        }

        if let data = suiteDefaults?.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([DraftExpense].self, from: data) {
            return decoded
        }

        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([DraftExpense].self, from: data) {
            return decoded
        }

        return []
    }

    private func saveToDisk(_ items: [DraftExpense]) {
        guard let data = try? JSONEncoder().encode(items) else { return }

        if let fileURL = sharedFileURL {
            try? data.write(to: fileURL, options: .atomic)
        }
        suiteDefaults?.set(data, forKey: Self.storageKey)
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
