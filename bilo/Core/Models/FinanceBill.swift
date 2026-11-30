import Foundation
import SwiftData

@Model
final class FinanceBill {
    var entityId: UUID? = nil
    var title: String
    var amount: Int
    var dueDate: Date
    var frequency: String // "Weekly", "Monthly", "Yearly"
    var categoryName: String
    var accountName: String
    var createdAt: Date
    var workspaceId: UUID?
    var accountId: UUID? = nil
    var categoryId: UUID? = nil

    init(
        entityId: UUID? = UUID(),
        title: String,
        amount: Int,
        dueDate: Date = .now,
        frequency: String = "Monthly",
        categoryName: String = "",
        accountName: String = "",
        createdAt: Date = .now,
        workspaceId: UUID? = nil,
        accountId: UUID? = nil,
        categoryId: UUID? = nil
    ) {
        self.entityId = entityId
        self.title = title
        self.amount = amount
        self.dueDate = dueDate
        self.frequency = frequency
        self.categoryName = categoryName
        self.accountName = accountName
        self.createdAt = createdAt
        self.workspaceId = workspaceId
        self.accountId = accountId
        self.categoryId = categoryId
    }

    @discardableResult
    func ensureEntityId() -> UUID {
        if let existing = entityId { return existing }
        let created = UUID()
        entityId = created
        return created
    }

    /// Advances `date` (defaulting to `dueDate`) by one recurrence interval (`Weekly`, `Monthly`, or `Yearly`).
    func nextDueDate(after date: Date? = nil, calendar: Calendar = .current) -> Date? {
        let base = date ?? dueDate
        switch frequency.lowercased() {
        case "weekly":
            return calendar.date(byAdding: .weekOfYear, value: 1, to: base)
        case "yearly":
            return calendar.date(byAdding: .year, value: 1, to: base)
        default:
            return calendar.date(byAdding: .month, value: 1, to: base)
        }
    }
}
