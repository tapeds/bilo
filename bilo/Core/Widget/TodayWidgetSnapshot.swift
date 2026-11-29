import Foundation
import SwiftUI
import WidgetKit

public struct TodayCategorySpend: Codable, Equatable, Sendable {
    public var name: String
    public var icon: String
    public var colorName: String?
    public var spentToday: Double
    public var budget: Int

    public init(name: String, icon: String, colorName: String? = nil, spentToday: Double = 0, budget: Int = 0) {
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.spentToday = spentToday
        self.budget = budget
    }
}

public struct TodayWidgetSnapshot: Codable, Equatable, Sendable {
    public var spentToday: Double
    public var safePerDay: Double
    public var currencyCode: String
    public var date: Date
    public var workspaceColorName: String?
    public var workspaceId: UUID?
    public var totalBudget: Int?
    public var cycleExpenses: Int?
    public var cycleStartDay: Int?
    public var cycleWeekendRule: CycleWeekendRule?
    public var cycleOverrides: [String: String]?
    public var upcomingDailyExpenses: [String: Double]?
    public var upcomingDailyBills: [String: Double]?
    public var trackedCategories: [TodayCategorySpend]?

    public init(
        spentToday: Double = 0,
        safePerDay: Double = 0,
        currencyCode: String = "IDR",
        date: Date = .now,
        workspaceColorName: String? = nil,
        workspaceId: UUID? = nil,
        totalBudget: Int? = nil,
        cycleExpenses: Int? = nil,
        cycleStartDay: Int? = nil,
        cycleWeekendRule: CycleWeekendRule? = nil,
        cycleOverrides: [String: String]? = nil,
        upcomingDailyExpenses: [String: Double]? = nil,
        upcomingDailyBills: [String: Double]? = nil,
        trackedCategories: [TodayCategorySpend]? = nil
    ) {
        self.spentToday = spentToday
        self.safePerDay = safePerDay
        self.currencyCode = currencyCode
        self.date = date
        self.workspaceColorName = workspaceColorName
        self.workspaceId = workspaceId
        self.totalBudget = totalBudget
        self.cycleExpenses = cycleExpenses
        self.cycleStartDay = cycleStartDay
        self.cycleWeekendRule = cycleWeekendRule
        self.cycleOverrides = cycleOverrides
        self.upcomingDailyExpenses = upcomingDailyExpenses
        self.upcomingDailyBills = upcomingDailyBills
        self.trackedCategories = trackedCategories
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 0
        let month = comps.month ?? 0
        let day = comps.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Returns a snapshot resolved for `targetDate`. When `targetDate` is on a subsequent calendar day
    /// after the snapshot's recorded `date`, `spentToday` calculates that day's scheduled spending
    /// (from upcomingDailyExpenses) instead of 0, and `safePerDay` is recalculated with intermediate
    /// passed expenses rolled forward without requiring the app to be opened.
    public func resolved(for targetDate: Date, calendar: Calendar = .current) -> TodayWidgetSnapshot {
        let snapshotDay = calendar.startOfDay(for: date)
        let targetDay = calendar.startOfDay(for: targetDate)

        guard targetDay > snapshotDay else {
            return self
        }

        let targetKey = Self.dayKey(for: targetDay, calendar: calendar)
        let resolvedSpentToday = upcomingDailyExpenses?[targetKey] ?? 0

        let resolvedSafePerDay: Double
        let resolvedCycleExpenses: Int?
        var isSameCycle = true

        if let totalBudget, let cycleExpenses, let cycleStartDay {
            let rule = CycleRule(
                startDay: cycleStartDay,
                weekendRule: cycleWeekendRule ?? .none,
                overrides: cycleOverrides ?? [:]
            )
            let snapshotCycleStart = FinanceMonthCycle.start(containing: snapshotDay, rule: rule, calendar: calendar)
            let targetCycleStart = FinanceMonthCycle.start(containing: targetDay, rule: rule, calendar: calendar)
            let targetNextCycle = FinanceMonthCycle.nextStart(after: targetCycleStart, rule: rule, calendar: calendar)
            let daysRemaining = max(calendar.dateComponents([.day], from: targetDay, to: targetNextCycle).day ?? 1, 1)

            isSameCycle = calendar.isDate(snapshotCycleStart, inSameDayAs: targetCycleStart)

            // Roll forward intermediate expenses that have passed between snapshotDay and targetDay
            var intermediateExpenses = 0.0

            // If in the same cycle, snapshotDay has now passed and its spent amount rolls forward into cycle expenses
            if isSameCycle {
                intermediateExpenses += spentToday
            }

            var cursor = calendar.date(byAdding: .day, value: 1, to: snapshotDay) ?? targetDay
            while cursor < targetDay {
                let cursorCycleStart = FinanceMonthCycle.start(containing: cursor, rule: rule, calendar: calendar)
                let inSameCycleAsTarget = calendar.isDate(cursorCycleStart, inSameDayAs: targetCycleStart)
                if inSameCycleAsTarget {
                    let key = Self.dayKey(for: cursor, calendar: calendar)
                    if isSameCycle {
                        // In the same cycle, only bills need to be added because future transactions
                        // were already included in the snapshot's base cycleExpenses.
                        intermediateExpenses += upcomingDailyBills?[key] ?? 0
                    } else {
                        // In a new cycle, all expenses (tx + bills) on passed days belong to the new cycle.
                        intermediateExpenses += upcomingDailyExpenses?[key] ?? 0
                    }
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }

            let baseExpenses = isSameCycle ? cycleExpenses : 0
            let effectiveExpenses = baseExpenses + Int(intermediateExpenses.rounded())
            resolvedSafePerDay = Double(max(totalBudget - effectiveExpenses, 0) / daysRemaining)
            resolvedCycleExpenses = effectiveExpenses
        } else {
            resolvedSafePerDay = safePerDay
            resolvedCycleExpenses = cycleExpenses
        }

        return TodayWidgetSnapshot(
            spentToday: resolvedSpentToday,
            safePerDay: resolvedSafePerDay,
            currencyCode: currencyCode,
            date: targetDate,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            totalBudget: totalBudget,
            cycleExpenses: resolvedCycleExpenses,
            cycleStartDay: cycleStartDay,
            cycleWeekendRule: cycleWeekendRule,
            cycleOverrides: cycleOverrides,
            upcomingDailyExpenses: upcomingDailyExpenses,
            upcomingDailyBills: upcomingDailyBills,
            trackedCategories: isSameCycle ? trackedCategories : nil
        )
    }

    public static let placeholder = TodayWidgetSnapshot(
        spentToday: 340_000,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now,
        trackedCategories: [
            TodayCategorySpend(name: "Food", icon: "fork.knife", colorName: "coral", spentToday: 180_000, budget: 3_000_000),
            TodayCategorySpend(name: "Transport", icon: "car.fill", colorName: "blue", spentToday: 90_000, budget: 1_500_000)
        ]
    )

    public static let zeroState = TodayWidgetSnapshot(
        spentToday: 0,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
    )

    public static let overBudget = TodayWidgetSnapshot(
        spentToday: 650_000,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
    )
}

public enum TodayWidgetFormatter {
    public static func currencySymbol(for code: String) -> String {
        switch code.uppercased() {
        case "IDR": return "Rp"
        case "JPY": return "¥"
        case "EUR": return "€"
        case "GBP": return "£"
        default: return "$"
        }
    }

    public static func formatCompactNumber(_ value: Int) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "−" : ""
        if absVal >= 1_000_000_000 {
            let formatted = String(format: absVal < 10_000_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)b"
        } else if absVal >= 1_000_000 {
            let formatted = String(format: absVal < 10_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)m"
        } else if absVal >= 1_000 {
            let formatted = String(format: absVal < 100_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)k"
        } else {
            return "\(sign)\(absVal)"
        }
    }

    public static func formatCompactCurrency(_ value: Int, code: String) -> String {
        let sign = value < 0 ? "−" : ""
        let symbol = currencySymbol(for: code)
        let absFormatted = formatCompactNumber(abs(value))
        return "\(sign)\(symbol) \(absFormatted)"
    }

    public static func locale(for code: String) -> Locale {
        code == "IDR" ? Locale(identifier: "id_ID") : .current
    }

    public static func formatCurrency(_ amount: Int, code: String) -> String {
        amount.formatted(.currency(code: code).locale(locale(for: code)).precision(.fractionLength(0)))
    }

    public static func categoryColor(named name: String?, categoryName: String? = nil) -> Color {
        switch name?.lowercased() {
        case "mint": return Palette.green
        case "coral": return Palette.coral
        case "lime": return Palette.lime
        case "blue": return Color(red: 0.22, green: 0.55, blue: 0.95)
        case "violet": return Color(red: 0.70, green: 0.53, blue: 0.92)
        case "amber": return Color(red: 0.95, green: 0.68, blue: 0.28)
        case "sky": return Color(red: 0.30, green: 0.72, blue: 0.96)
        case "indigo": return Color(red: 0.40, green: 0.43, blue: 0.93)
        case "rose": return Color(red: 0.94, green: 0.42, blue: 0.62)
        case "teal": return Color(red: 0.10, green: 0.72, blue: 0.68)
        case "orange": return Color(red: 0.98, green: 0.53, blue: 0.22)
        case "grey", "slate": return Color(red: 0.55, green: 0.58, blue: 0.65)
        default:
            switch categoryName?.lowercased() {
            case "food & dining", "food": return Palette.coral
            case "transport", "transportation": return Color(red: 0.22, green: 0.55, blue: 0.95)
            case "shopping": return Palette.green
            case "bills & utilities", "utilities": return Palette.lime
            case "subscriptions": return Palette.muted
            default: return Color(red: 0.55, green: 0.58, blue: 0.65)
            }
        }
    }
}

public final class TodayWidgetDataManager {
    public static let shared = TodayWidgetDataManager()
    public static let appGroupID = "group.farrell.bilo"
    public static let snapshotKey = "today_widget_snapshot"
    public static let fileName = "today_widget_snapshot.json"

    private var sharedFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
            .appendingPathComponent(Self.fileName)
    }

    private var suiteDefaults: UserDefaults? {
        UserDefaults(suiteName: Self.appGroupID)
    }

    private var lastSavedData: Data?

    private init() {}

    public func loadSnapshot(for targetDate: Date = .now, calendar: Calendar = .current) -> TodayWidgetSnapshot {
        let decoder = JSONDecoder()
        let candidates: [Data?] = [
            sharedFileURL.flatMap { try? Data(contentsOf: $0) },
            suiteDefaults?.data(forKey: Self.snapshotKey),
            UserDefaults.standard.data(forKey: Self.snapshotKey)
        ]
        for case let data? in candidates {
            if let snapshot = try? decoder.decode(TodayWidgetSnapshot.self, from: data) {
                return snapshot.resolved(for: targetDate, calendar: calendar)
            }
        }
        return TodayWidgetSnapshot(spentToday: 0, safePerDay: 0, currencyCode: "IDR", date: targetDate)
    }

    public func saveSnapshot(_ snapshot: TodayWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        if let lastSavedData, lastSavedData == data {
            return
        }
        lastSavedData = data

        // 1. Write to shared App Group directory file
        if let fileURL = sharedFileURL {
            try? data.write(to: fileURL, options: .atomic)
        }

        // 2. Write to shared App Group UserDefaults suite
        suiteDefaults?.set(data, forKey: Self.snapshotKey)

        // 3. Write to standard UserDefaults (in-app preview/fallback)
        UserDefaults.standard.set(data, forKey: Self.snapshotKey)

        // 4. Request WidgetKit to refresh timelines immediately
        WidgetCenter.shared.reloadTimelines(ofKind: "TodayExpenseWidget")
    }
}
