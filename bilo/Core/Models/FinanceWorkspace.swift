import Foundation
import SwiftData

@Model
final class FinanceWorkspace {
    var id: UUID
    var name: String
    var icon: String
    var colorName: String
    var currencyCode: String
    var isDefault: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        icon: String = "square.grid.2x2.fill",
        colorName: String = "mint",
        currencyCode: String = "IDR",
        isDefault: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.currencyCode = currencyCode
        self.isDefault = isDefault
        self.createdAt = createdAt
    }
}

extension FinanceWorkspace {
    static let defaultName = "Default"

    static func makeDefault(currencyCode: String = "IDR") -> FinanceWorkspace {
        FinanceWorkspace(
            name: defaultName,
            icon: "square.grid.2x2.fill",
            colorName: "mint",
            currencyCode: currencyCode,
            isDefault: true
        )
    }

    func matches(workspaceId: UUID?) -> Bool {
        if let workspaceId {
            return workspaceId == self.id
        }
        return self.isDefault
    }
}
