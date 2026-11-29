import Foundation

public enum CycleWeekendRule: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case previousWeekday
    case nextWeekday

    public var label: String {
        switch self {
        case .none: return "Keep exact date"
        case .previousWeekday: return "Previous weekday"
        case .nextWeekday: return "Next weekday"
        }
    }
}

public struct CycleMonth: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int

    public init(year: Int, month: Int) {
        let totalMonths = year * 12 + (month - 1)
        let normalizedYear = Int(floor(Double(totalMonths) / 12.0))
        let normalizedMonth = totalMonths - normalizedYear * 12 + 1
        self.year = normalizedYear
        self.month = normalizedMonth
    }

    public init?(key: String) {
        let parts = key.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month) else {
            return nil
        }
        self.year = year
        self.month = month
    }

    public var key: String {
        String(format: "%04d-%02d", year, month)
    }

    public func offset(by months: Int) -> CycleMonth {
        CycleMonth(year: year, month: month + months)
    }

    public static func < (lhs: CycleMonth, rhs: CycleMonth) -> Bool {
        if lhs.year != rhs.year {
            return lhs.year < rhs.year
        }
        return lhs.month < rhs.month
    }

    public func displayTitle(calendar: Calendar = .current) -> String {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else {
            return key
        }
        return date.formatted(.dateTime.month(.wide).year())
    }
}

public struct CycleRule: Codable, Equatable, Sendable {
    public var startDay: Int
    public var weekendRule: CycleWeekendRule
    /// Keyed by nominal "YYYY-MM" -> custom start date "YYYY-MM-DD".
    public var overrides: [String: String]

    public init(
        startDay: Int = 1,
        weekendRule: CycleWeekendRule = .none,
        overrides: [String: String] = [:]
    ) {
        self.startDay = startDay.clamped(to: 1...31)
        self.weekendRule = weekendRule
        self.overrides = overrides
    }

    public static func dateKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    public static func parseDateKey(_ key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    public func overrideDate(for cycleMonth: CycleMonth, calendar: Calendar = .current) -> Date? {
        guard let raw = overrides[cycleMonth.key] else { return nil }
        return Self.parseDateKey(raw, calendar: calendar)
    }

    public func hasOverride(for cycleMonth: CycleMonth) -> Bool {
        overrides[cycleMonth.key] != nil
    }
}

public struct CycleProgress: Equatable, Sendable {
    public let cycleMonth: CycleMonth
    public let start: Date
    public let nextStart: Date
    public let length: Int
    public let elapsedDays: Int
    /// Remaining days including today (min 1) — used for Safe-to-Spend daily division.
    public let daysRemainingInclusive: Int
    /// Remaining full days strictly after today (min 0) — used for "X days left" labels.
    public let daysAfterToday: Int
}

public enum FinanceMonthCycle {
    public static func cycleProgress(
        asOf date: Date = .now,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> CycleProgress {
        let today = calendar.startOfDay(for: date)
        let month = cycleMonth(containing: date, rule: rule, calendar: calendar)
        let start = startDate(for: month, rule: rule, calendar: calendar)
        let next = nextStart(after: start, rule: rule, calendar: calendar)
        let length = max(calendar.dateComponents([.day], from: start, to: next).day ?? 30, 1)
        let rawElapsed = (calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        let elapsedDays = rawElapsed.clamped(to: 1...length)
        let daysRemainingInclusive = max(calendar.dateComponents([.day], from: today, to: next).day ?? 1, 1)
        let daysAfterToday = max(length - elapsedDays, 0)
        return CycleProgress(
            cycleMonth: month,
            start: start,
            nextStart: next,
            length: length,
            elapsedDays: elapsedDays,
            daysRemainingInclusive: daysRemainingInclusive,
            daysAfterToday: daysAfterToday
        )
    }
    public static func defaultStartDate(
        for cycleMonth: CycleMonth,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        let safeDay = rule.startDay.clamped(to: 1...31)
        guard let monthStart = calendar.date(from: DateComponents(year: cycleMonth.year, month: cycleMonth.month, day: 1)) else {
            return Date()
        }
        let lastDay = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 28
        var components = DateComponents(year: cycleMonth.year, month: cycleMonth.month, day: min(safeDay, lastDay))
        components.hour = 0
        components.minute = 0
        components.second = 0
        guard let baseDate = calendar.date(from: components) else {
            return monthStart
        }

        let weekday = calendar.component(.weekday, from: baseDate) // 1 = Sunday, 7 = Saturday
        switch rule.weekendRule {
        case .none:
            return baseDate
        case .previousWeekday:
            if weekday == 7 {
                return calendar.date(byAdding: .day, value: -1, to: baseDate) ?? baseDate
            } else if weekday == 1 {
                return calendar.date(byAdding: .day, value: -2, to: baseDate) ?? baseDate
            }
            return baseDate
        case .nextWeekday:
            if weekday == 7 {
                return calendar.date(byAdding: .day, value: 2, to: baseDate) ?? baseDate
            } else if weekday == 1 {
                return calendar.date(byAdding: .day, value: 1, to: baseDate) ?? baseDate
            }
            return baseDate
        }
    }

    public static func startDate(
        for cycleMonth: CycleMonth,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        if let overrideDate = rule.overrideDate(for: cycleMonth, calendar: calendar) {
            return calendar.startOfDay(for: overrideDate)
        }
        return defaultStartDate(for: cycleMonth, rule: rule, calendar: calendar)
    }

    public static func cycleMonth(
        containing date: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> CycleMonth {
        let comps = calendar.dateComponents([.year, .month], from: date)
        var candidate = CycleMonth(year: comps.year ?? 2025, month: comps.month ?? 1)

        var forwardGuard = 0
        while forwardGuard < 3 {
            let nextMonth = candidate.offset(by: 1)
            let nextStart = startDate(for: nextMonth, rule: rule, calendar: calendar)
            if date >= nextStart {
                candidate = nextMonth
                forwardGuard += 1
            } else {
                break
            }
        }

        var backwardGuard = 0
        while backwardGuard < 3 {
            let candidateStart = startDate(for: candidate, rule: rule, calendar: calendar)
            if date < candidateStart {
                candidate = candidate.offset(by: -1)
                backwardGuard += 1
            } else {
                break
            }
        }

        return candidate
    }

    public static func start(
        containing date: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        let month = cycleMonth(containing: date, rule: rule, calendar: calendar)
        return startDate(for: month, rule: rule, calendar: calendar)
    }

    public static func nextStart(
        after start: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        let month = cycleMonth(containing: start, rule: rule, calendar: calendar)
        return startDate(for: month.offset(by: 1), rule: rule, calendar: calendar)
    }

    public static func previousStart(
        before start: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        let month = cycleMonth(containing: start, rule: rule, calendar: calendar)
        return startDate(for: month.offset(by: -1), rule: rule, calendar: calendar)
    }

    public static func end(
        after start: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Date {
        let nextCycle = nextStart(after: start, rule: rule, calendar: calendar)
        return calendar.date(byAdding: .day, value: -1, to: nextCycle) ?? nextCycle
    }

    public static func contains(
        _ date: Date,
        cycleStarting start: Date,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> Bool {
        let next = nextStart(after: start, rule: rule, calendar: calendar)
        return date >= start && date < next
    }

    public static func title(
        for start: Date,
        rule: CycleRule,
        includeYear: Bool = false,
        calendar: Calendar = .current
    ) -> String {
        let end = end(after: start, rule: rule, calendar: calendar)
        func format(_ date: Date) -> String {
            let base = date.formatted(.dateTime.month(.abbreviated).day())
            return includeYear ? "\(base), \(calendar.component(.year, from: date))" : base
        }
        return "\(format(start)) – \(format(end))"
    }

    /// Valid date range for overriding a specific nominal cycle month without overlapping adjacent cycles.
    public static func overrideBounds(
        for cycleMonth: CycleMonth,
        rule: CycleRule,
        calendar: Calendar = .current
    ) -> ClosedRange<Date> {
        let prevStart = startDate(for: cycleMonth.offset(by: -1), rule: rule, calendar: calendar)
        let nextStart = startDate(for: cycleMonth.offset(by: 1), rule: rule, calendar: calendar)
        let minDate = calendar.date(byAdding: .day, value: 1, to: prevStart) ?? prevStart
        let maxDate = calendar.date(byAdding: .day, value: -1, to: nextStart) ?? nextStart
        return minDate...max(minDate, maxDate)
    }

    // MARK: - Backwards-compatible startDay overloads

    public static func start(containing date: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        start(containing: date, rule: CycleRule(startDay: startDay), calendar: calendar)
    }

    public static func nextStart(after start: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        nextStart(after: start, rule: CycleRule(startDay: startDay), calendar: calendar)
    }

    public static func end(after start: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        end(after: start, rule: CycleRule(startDay: startDay), calendar: calendar)
    }

    public static func contains(_ date: Date, cycleStarting start: Date, startDay: Int, calendar: Calendar = .current) -> Bool {
        contains(date, cycleStarting: start, rule: CycleRule(startDay: startDay), calendar: calendar)
    }

    public static func title(for start: Date, startDay: Int, includeYear: Bool = false, calendar: Calendar = .current) -> String {
        title(for: start, rule: CycleRule(startDay: startDay), includeYear: includeYear, calendar: calendar)
    }
}
