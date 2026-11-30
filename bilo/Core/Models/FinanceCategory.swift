import Foundation
import SwiftData

@Model
final class FinanceCategory {
    var entityId: UUID? = nil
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

    init(entityId: UUID? = UUID(), name: String, icon: String, budget: Int = 0, colorName: String? = "mint", workspaceId: UUID? = nil, trackInSafeToSpend: Bool = false) {
        self.entityId = entityId
        self.name = name
        self.icon = icon
        self.budget = budget
        self.colorName = colorName
        self.workspaceId = workspaceId
        self.isTrackedInSafeToSpend = trackInSafeToSpend
    }

    @discardableResult
    func ensureEntityId() -> UUID {
        if let existing = entityId { return existing }
        let created = UUID()
        entityId = created
        return created
    }
}
