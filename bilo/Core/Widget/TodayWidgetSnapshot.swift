import Foundation
import WidgetKit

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

    public init(
        spentToday: Double = 0,
        safePerDay: Double = 0,
        currencyCode: String = "IDR",
        date: Date = .now,
        workspaceColorName: String? = nil,
        workspaceId: UUID? = nil,
        totalBudget: Int? = nil,
        cycleExpenses: Int? = nil,
        cycleStartDay: Int? = nil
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
    }

    /// Returns a snapshot resolved for `targetDate`. When `targetDate` is on a subsequent calendar day
    /// after the snapshot's recorded `date`, `spentToday` resets to `0` and `safePerDay` is recalculated
    /// for the new day (or new budget cycle) without requiring the app to be opened.
    public func resolved(for targetDate: Date, calendar: Calendar = .current) -> TodayWidgetSnapshot {
        let snapshotDay = calendar.startOfDay(for: date)
        let targetDay = calendar.startOfDay(for: targetDate)

        guard targetDay > snapshotDay else {
            return self
        }

        let resolvedSafePerDay: Double
        let resolvedCycleExpenses: Int?

        if let totalBudget, let cycleExpenses, let cycleStartDay {
            let snapshotCycleStart = Self.cycleStart(containing: snapshotDay, startDay: cycleStartDay, calendar: calendar)
            let targetCycleStart = Self.cycleStart(containing: targetDay, startDay: cycleStartDay, calendar: calendar)
            let targetNextCycle = Self.nextCycleStart(after: targetCycleStart, startDay: cycleStartDay, calendar: calendar)
            let daysRemaining = max(calendar.dateComponents([.day], from: targetDay, to: targetNextCycle).day ?? 1, 1)

            let isSameCycle = calendar.isDate(snapshotCycleStart, inSameDayAs: targetCycleStart)
            let effectiveExpenses = isSameCycle ? cycleExpenses : 0
            resolvedSafePerDay = Double(max(totalBudget - effectiveExpenses, 0) / daysRemaining)
            resolvedCycleExpenses = effectiveExpenses
        } else {
            resolvedSafePerDay = safePerDay
            resolvedCycleExpenses = cycleExpenses
        }

        return TodayWidgetSnapshot(
            spentToday: 0,
            safePerDay: resolvedSafePerDay,
            currencyCode: currencyCode,
            date: targetDate,
            workspaceColorName: workspaceColorName,
            workspaceId: workspaceId,
            totalBudget: totalBudget,
            cycleExpenses: resolvedCycleExpenses,
            cycleStartDay: cycleStartDay
        )
    }

    private static func cycleStart(containing date: Date, startDay: Int, calendar: Calendar) -> Date {
        let safeDay = min(max(startDay, 1), 31)
        func cycleDate(in month: Date) -> Date {
            let range = calendar.range(of: .day, in: .month, for: month)
            var components = calendar.dateComponents([.year, .month], from: month)
            components.day = min(safeDay, range?.count ?? 28)
            return calendar.date(from: components) ?? month
        }

        let currentMonthStart = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let candidate = cycleDate(in: currentMonthStart)
        guard date < candidate,
              let previousMonth = calendar.date(byAdding: .month, value: -1, to: currentMonthStart) else {
            return candidate
        }
        return cycleDate(in: previousMonth)
    }

    private static func nextCycleStart(after start: Date, startDay: Int, calendar: Calendar) -> Date {
        let safeDay = min(max(startDay, 1), 31)
        let monthStart = calendar.dateInterval(of: .month, for: start)?.start ?? start
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let lastDay = calendar.range(of: .day, in: .month, for: nextMonth)?.count ?? 28
        var components = calendar.dateComponents([.year, .month], from: nextMonth)
        components.day = min(safeDay, lastDay)
        return calendar.date(from: components) ?? nextMonth
    }

    public static let placeholder = TodayWidgetSnapshot(
        spentToday: 340_000,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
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

    private init() {}

    public func loadSnapshot(for targetDate: Date = .now, calendar: Calendar = .current) -> TodayWidgetSnapshot {
        // 1. Try reading from shared App Group directory file
        if let fileURL = sharedFileURL,
           let data = try? Data(contentsOf: fileURL),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot.resolved(for: targetDate, calendar: calendar)
        }

        // 2. Try reading from shared App Group UserDefaults suite
        if let data = suiteDefaults?.data(forKey: Self.snapshotKey),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot.resolved(for: targetDate, calendar: calendar)
        }

        // 3. Try reading from standard UserDefaults
        if let data = UserDefaults.standard.data(forKey: Self.snapshotKey),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot.resolved(for: targetDate, calendar: calendar)
        }

        // 4. Fallback to clean real zero-state (never fake placeholder numbers!)
        return TodayWidgetSnapshot(spentToday: 0, safePerDay: 0, currencyCode: "IDR", date: targetDate)
    }

    public func saveSnapshot(_ snapshot: TodayWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }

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
