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
    var cycleStartDay: Int?
    var cycleWeekendRuleRaw: String?
    var cycleOverridesData: Data?

    init(
        id: UUID = UUID(),
        name: String,
        icon: String = "square.grid.2x2.fill",
        colorName: String = "mint",
        currencyCode: String = "IDR",
        isDefault: Bool = false,
        createdAt: Date = .now,
        cycleStartDay: Int? = nil,
        cycleWeekendRuleRaw: String? = nil,
        cycleOverridesData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.currencyCode = currencyCode
        self.isDefault = isDefault
        self.createdAt = createdAt
        self.cycleStartDay = cycleStartDay
        self.cycleWeekendRuleRaw = cycleWeekendRuleRaw
        self.cycleOverridesData = cycleOverridesData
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

    var cycleWeekendRule: CycleWeekendRule {
        get {
            CycleWeekendRule(rawValue: cycleWeekendRuleRaw ?? "") ?? .none
        }
        set {
            cycleWeekendRuleRaw = newValue.rawValue
        }
    }

    var cycleOverrides: [String: String] {
        get {
            guard let data = cycleOverridesData,
                  let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
                return [:]
            }
            return decoded
        }
        set {
            if newValue.isEmpty {
                cycleOverridesData = nil
            } else {
                cycleOverridesData = try? JSONEncoder().encode(newValue)
            }
        }
    }

    func resolvedCycleRule(fallbackStartDay: Int = 1) -> CycleRule {
        CycleRule(
            startDay: cycleStartDay ?? fallbackStartDay,
            weekendRule: cycleWeekendRule,
            overrides: cycleOverrides
        )
    }

    func setCycleOverride(for cycleMonth: CycleMonth, date: Date?, calendar: Calendar = .current) {
        var current = cycleOverrides
        if let date {
            current[cycleMonth.key] = CycleRule.dateKey(for: date, calendar: calendar)
        } else {
            current.removeValue(forKey: cycleMonth.key)
        }
        cycleOverrides = current
    }
}
