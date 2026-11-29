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
        CycleRule.dateKey(for: date, calendar: calendar)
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
            let effectiveExpenses = baseExpenses + intermediateExpenses.roundedInt
            resolvedSafePerDay = Double(FinanceMath.dailyAllowance(budget: totalBudget, baselineExpenses: effectiveExpenses, daysRemaining: daysRemaining))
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
