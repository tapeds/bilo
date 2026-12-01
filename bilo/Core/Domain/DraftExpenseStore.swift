import Foundation
import Combine
import SwiftData

struct DraftExpense: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var type: String
    var accountName: String
    var categoryName: String
    var date: Date
    var workspaceId: UUID?
    var notificationSource: String?
    var notificationBody: String?

    init(
        id: UUID = UUID(),
        title: String = "",
        amount: Double,
        type: String = "Expense",
        accountName: String = "",
        categoryName: String = "",
        date: Date = .now,
        workspaceId: UUID? = nil,
        notificationSource: String? = nil,
        notificationBody: String? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.type = type
        self.accountName = accountName
        self.categoryName = categoryName
        self.date = date
        self.workspaceId = workspaceId
        self.notificationSource = notificationSource
        self.notificationBody = notificationBody
    }

    enum CodingKeys: String, CodingKey {
        case id, title, amount, type, accountName, categoryName, date, workspaceId, notificationSource, notificationBody
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        amount = try container.decode(Double.self, forKey: .amount)
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? "Expense"
        accountName = try container.decodeIfPresent(String.self, forKey: .accountName) ?? ""
        categoryName = try container.decodeIfPresent(String.self, forKey: .categoryName) ?? ""
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? .now
        workspaceId = try container.decodeIfPresent(UUID.self, forKey: .workspaceId)
        notificationSource = try container.decodeIfPresent(String.self, forKey: .notificationSource)
        notificationBody = try container.decodeIfPresent(String.self, forKey: .notificationBody)
    }

    func resolvedCategoryName(
        expenseCategories: [String],
        incomeCategories: [String] = CategoryStyle.fallbackIncomeCategories.map(\.name)
    ) -> String? {
        let transactionType = TransactionType(rawOrDefault: type)
        let pool: [String]
        switch transactionType {
        case .expense:
            pool = expenseCategories.isEmpty ? CategoryStyle.fallbackExpenseCategories.map(\.name) : expenseCategories
        case .income:
            pool = incomeCategories
        case .transfer, .reimbursement, .creditPayment:
            return nil
        }

        return NotificationTransactionParser.matchCategory(
            signals: [categoryName, notificationSource, title, notificationBody],
            availableCategories: pool
        )
    }
}

@MainActor
final class DraftExpenseStore: ObservableObject {
    static let shared = DraftExpenseStore()

    static let appGroupID = AppGroupDataStorage.defaultAppGroupID
    static let storageKey = "bilo_draft_expenses"
    static let fileName = "bilo_draft_expenses.json"

    @Published private(set) var drafts: [DraftExpense] = []

    private let store: AppGroupCodableStore<[DraftExpense]>

    init(storage: KeyedDataStorage = AppGroupDataStorage(), loadInitial: Bool = true) {
        self.store = AppGroupCodableStore(key: Self.storageKey, fileName: Self.fileName, storage: storage)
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
        notificationSource: String? = nil,
        titleOverride: String? = nil,
        accountName: String? = nil,
        categoryName: String? = nil,
        date: Date = .now,
        workspaceId: UUID? = nil
    ) -> DraftExpense? {
        guard let parsed = NotificationTransactionParser.parse(
            notificationText,
            source: notificationSource,
            titleOverride: titleOverride
        ) else {
            return nil
        }

        let resolvedAccount = accountName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCategory = categoryName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedSource = notificationSource?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedBody = notificationText.trimmingCharacters(in: .whitespacesAndNewlines)

        let draft = DraftExpense(
            title: parsed.merchantName,
            amount: parsed.amount,
            type: parsed.type,
            accountName: (resolvedAccount?.isEmpty == false ? resolvedAccount : parsed.detectedAccountHint) ?? "",
            categoryName: resolvedCategory ?? "",
            date: date,
            workspaceId: workspaceId,
            notificationSource: cleanedSource?.isEmpty == false ? cleanedSource : nil,
            notificationBody: cleanedBody.isEmpty ? nil : cleanedBody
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
        store.clear()
    }

    @discardableResult
    func confirmDraft(
        _ draft: DraftExpense,
        title: String,
        type: String? = nil,
        categoryName: String,
        accountName: String,
        workspaceId: UUID?,
        in modelContext: ModelContext
    ) -> FinanceTransaction {
        let ledger = FinanceLedger(
            modelContext: modelContext,
            onRemoveDraft: { [weak self] id in self?.removeDraft(id: id) }
        )
        return ledger.confirmDraft(
            draft,
            title: title,
            type: type,
            categoryName: categoryName,
            accountName: accountName,
            workspaceId: workspaceId
        )
    }

    private func loadFromDisk() -> [DraftExpense] {
        store.load() ?? []
    }

    private func saveToDisk(_ items: [DraftExpense]) {
        store.save(items)
    }
}
