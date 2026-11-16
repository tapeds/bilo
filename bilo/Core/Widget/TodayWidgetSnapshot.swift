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
    public var upcomingDailyExpenses: [String: Double]?
    public var upcomingDailyBills: [String: Double]?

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
        upcomingDailyExpenses: [String: Double]? = nil,
        upcomingDailyBills: [String: Double]? = nil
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
        self.upcomingDailyExpenses = upcomingDailyExpenses
        self.upcomingDailyBills = upcomingDailyBills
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

        if let totalBudget, let cycleExpenses, let cycleStartDay {
            let snapshotCycleStart = FinanceMonthCycle.start(containing: snapshotDay, startDay: cycleStartDay, calendar: calendar)
            let targetCycleStart = FinanceMonthCycle.start(containing: targetDay, startDay: cycleStartDay, calendar: calendar)
            let targetNextCycle = FinanceMonthCycle.nextStart(after: targetCycleStart, startDay: cycleStartDay, calendar: calendar)
            let daysRemaining = max(calendar.dateComponents([.day], from: targetDay, to: targetNextCycle).day ?? 1, 1)

            let isSameCycle = calendar.isDate(snapshotCycleStart, inSameDayAs: targetCycleStart)

            // Roll forward intermediate expenses that have passed between snapshotDay and targetDay
            var intermediateExpenses = 0.0
            var cursor = calendar.date(byAdding: .day, value: 1, to: snapshotDay) ?? targetDay
            while cursor < targetDay {
                let cursorCycleStart = FinanceMonthCycle.start(containing: cursor, startDay: cycleStartDay, calendar: calendar)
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
            upcomingDailyExpenses: upcomingDailyExpenses,
            upcomingDailyBills: upcomingDailyBills
        )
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

    public static func locale(for code: String) -> Locale {
        code == "IDR" ? Locale(identifier: "id_ID") : .current
    }

    public static func formatCurrency(_ amount: Int, code: String) -> String {
        amount.formatted(.currency(code: code).locale(locale(for: code)).precision(.fractionLength(0)))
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
