import Foundation
import SwiftData

@Model
final class FinanceCategory {
    var name: String
    var icon: String
    var budget: Int
    var colorName: String?
    var workspaceId: UUID?
    private var isTrackedInSafeToSpend: Bool? = false

    var trackInSafeToSpend: Bool {
        get { isTrackedInSafeToSpend ?? false }
        set { isTrackedInSafeToSpend = newValue }
    }

    init(name: String, icon: String, budget: Int = 0, colorName: String? = "mint", workspaceId: UUID? = nil, trackInSafeToSpend: Bool = false) {
        self.name = name
        self.icon = icon
        self.budget = budget
        self.colorName = colorName
        self.workspaceId = workspaceId
        self.isTrackedInSafeToSpend = trackInSafeToSpend
    }
}
