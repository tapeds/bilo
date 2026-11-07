import Foundation
import SwiftData

@Model
final class FinanceBill {
    var title: String
    var amount: Int
    var dueDate: Date
    var frequency: String // "Weekly", "Monthly", "Yearly"
    var categoryName: String
    var accountName: String
    var createdAt: Date
    var workspaceId: UUID?

    init(
        title: String,
        amount: Int,
        dueDate: Date = .now,
        frequency: String = "Monthly",
        categoryName: String = "",
        accountName: String = "",
        createdAt: Date = .now,
        workspaceId: UUID? = nil
    ) {
        self.title = title
        self.amount = amount
        self.dueDate = dueDate
        self.frequency = frequency
        self.categoryName = categoryName
        self.accountName = accountName
        self.createdAt = createdAt
        self.workspaceId = workspaceId
    }
}
