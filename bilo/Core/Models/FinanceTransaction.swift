import Foundation
import SwiftData

@Model
final class FinanceTransaction {
    var title: String
    var amount: Double
    var type: String
    var accountName: String
    var categoryName: String
    var note: String
    var date: Date
    var isRecurring: Bool
    var isSplit: Bool
    var workspaceId: UUID?

    init(title: String, amount: Double, type: String, accountName: String, categoryName: String,
         note: String = "", date: Date = .now, isRecurring: Bool = false, isSplit: Bool = false,
         workspaceId: UUID? = nil) {
        self.title = title
        self.amount = amount
        self.type = type
        self.accountName = accountName
        self.categoryName = categoryName
        self.note = note
        self.date = date
        self.isRecurring = isRecurring
        self.isSplit = isSplit
        self.workspaceId = workspaceId
    }
}
