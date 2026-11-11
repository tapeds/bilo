import Foundation
import SwiftData

@Model
final class FinanceTransaction {
    var title: String
    var amount: Double
    var type: String
    var accountName: String
    var categoryName: String
    var date: Date
    var isRecurring: Bool
    var workspaceId: UUID?

    init(title: String, amount: Double, type: String, accountName: String, categoryName: String,
         date: Date = .now, isRecurring: Bool = false,
         workspaceId: UUID? = nil) {
        self.title = title
        self.amount = amount
        self.type = type
        self.accountName = accountName
        self.categoryName = categoryName
        self.date = date
        self.isRecurring = isRecurring
        self.workspaceId = workspaceId
    }

    var isRegularExpense: Bool {
        type == "Expense" && title != "Balance adjustment" && title != "Initial balance"
    }

    var isRegularIncome: Bool {
        type == "Income" && title != "Balance adjustment" && title != "Initial balance"
    }
}
