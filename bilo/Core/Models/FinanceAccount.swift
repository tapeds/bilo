import Foundation
import SwiftData

@Model
final class FinanceAccount {
    var name: String
    var kind: String
    var balance: Int
    var colorName: String?
    var workspaceId: UUID?

    init(name: String, kind: String, balance: Int = 0, colorName: String? = nil, workspaceId: UUID? = nil) {
        self.name = name
        self.kind = kind
        self.balance = balance
        self.colorName = colorName
        self.workspaceId = workspaceId
    }
}
