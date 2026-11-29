import Foundation
import SwiftData

@Model
final class BudgetShift {
    var id: UUID
    var fromCategoryName: String
    var toCategoryName: String
    var amount: Int
    var date: Date
    var cycleStartDate: Date
    var workspaceId: UUID?

    init(
        id: UUID = UUID(),
        fromCategoryName: String,
        toCategoryName: String,
        amount: Int,
        date: Date = .now,
        cycleStartDate: Date,
        workspaceId: UUID? = nil
    ) {
        self.id = id
        self.fromCategoryName = fromCategoryName
        self.toCategoryName = toCategoryName
        self.amount = amount
        self.date = date
        self.cycleStartDate = cycleStartDate
        self.workspaceId = workspaceId
    }
}
