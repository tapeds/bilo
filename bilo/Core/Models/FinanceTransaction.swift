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
    var splitId: UUID? = nil
    var personalAmount: Double? = nil

    init(title: String, amount: Double, type: String, accountName: String, categoryName: String,
         date: Date = .now, isRecurring: Bool = false,
         workspaceId: UUID? = nil,
         splitId: UUID? = nil,
         personalAmount: Double? = nil) {
        self.title = title
        self.amount = amount
        self.type = type
        self.accountName = accountName
        self.categoryName = categoryName
        self.date = date
        self.isRecurring = isRecurring
        self.workspaceId = workspaceId
        self.splitId = splitId
        self.personalAmount = personalAmount
    }

    /// The portion of this transaction that counts toward personal budgets & expenses.
    /// For non-split transactions, this equals `amount`. For split expenses, this equals the user's share.
    var effectivePersonalAmount: Double {
        personalAmount ?? amount
    }

    var isSplitExpense: Bool {
        type == "Expense" && splitId != nil
    }

    var isReimbursement: Bool {
        type == "Reimbursement"
    }

    var isRegularExpense: Bool {
        type == "Expense" && title != "Balance adjustment" && title != "Initial balance"
    }

    var isRegularIncome: Bool {
        type == "Income" && title != "Balance adjustment" && title != "Initial balance"
    }
}
