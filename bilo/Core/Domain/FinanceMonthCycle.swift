import Foundation

enum FinanceMonthCycle {
    static func start(containing date: Date, startDay: Int, calendar: Calendar = .current) -> Date {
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
              let previousMonth = calendar.date(byAdding: .month, value: -1, to: currentMonthStart) else { return candidate }
        return cycleDate(in: previousMonth)
    }

    static func nextStart(after start: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        let safeDay = min(max(startDay, 1), 31)
        let monthStart = calendar.dateInterval(of: .month, for: start)?.start ?? start
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let lastDay = calendar.range(of: .day, in: .month, for: nextMonth)?.count ?? 28
        var components = calendar.dateComponents([.year, .month], from: nextMonth)
        components.day = min(safeDay, lastDay)
        return calendar.date(from: components) ?? nextMonth
    }

    static func end(after start: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        let nextCycle = nextStart(after: start, startDay: startDay, calendar: calendar)
        return calendar.date(byAdding: .day, value: -1, to: nextCycle) ?? nextCycle
    }

    static func contains(_ date: Date, cycleStarting start: Date, startDay: Int, calendar: Calendar = .current) -> Bool {
        let next = nextStart(after: start, startDay: startDay, calendar: calendar)
        return date >= start && date < next
    }

    static func title(for start: Date, startDay: Int, includeYear: Bool = false, calendar: Calendar = .current) -> String {
        let end = end(after: start, startDay: startDay, calendar: calendar)
        let startText = includeYear
            ? "\(start.formatted(.dateTime.month(.abbreviated).day())), \(calendar.component(.year, from: start))"
            : start.formatted(.dateTime.month(.abbreviated).day())
        let endText = includeYear
            ? "\(end.formatted(.dateTime.month(.abbreviated).day())), \(calendar.component(.year, from: end))"
            : end.formatted(.dateTime.month(.abbreviated).day())
        return "\(startText) – \(endText)"
    }
}
