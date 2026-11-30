import Foundation
import SwiftData

@Model
final class FinanceAccount {
    var entityId: UUID? = nil
    var name: String
    var kind: String
    var balance: Int
    var colorName: String?
    var workspaceId: UUID?
    var creditLimit: Int? = nil
    var statementDay: Int? = nil
    var dueDay: Int? = nil

    init(
        entityId: UUID? = UUID(),
        name: String,
        kind: String,
        balance: Int = 0,
        colorName: String? = nil,
        workspaceId: UUID? = nil,
        creditLimit: Int? = nil,
        statementDay: Int? = nil,
        dueDay: Int? = nil
    ) {
        self.entityId = entityId
        self.name = name
        self.kind = kind
        self.balance = balance
        self.colorName = colorName
        self.workspaceId = workspaceId
        self.creditLimit = creditLimit
        self.statementDay = statementDay
        self.dueDay = dueDay
    }

    @discardableResult
    func ensureEntityId() -> UUID {
        if let existing = entityId { return existing }
        let created = UUID()
        entityId = created
        return created
    }

    var isCreditAccount: Bool {
        kind == "Credit"
    }

    var owedAmount: Int {
        guard isCreditAccount else { return 0 }
        return max(-balance, 0)
    }

    var availableCredit: Int? {
        guard isCreditAccount, let limit = creditLimit, limit > 0 else { return nil }
        return max(limit - owedAmount, 0)
    }

    var effectiveStatementDay: Int {
        (statementDay ?? 15).clamped(to: 1...31)
    }

    var effectiveDueDay: Int {
        (dueDay ?? 1).clamped(to: 1...31)
    }
}
