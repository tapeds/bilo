import Foundation
import SwiftData

@Model
final class FinanceCategory {
    var name: String
    var icon: String
    var budget: Int
    var colorName: String?

    init(name: String, icon: String, budget: Int = 0, colorName: String? = "mint") {
        self.name = name
        self.icon = icon
        self.budget = budget
        self.colorName = colorName
    }
}
