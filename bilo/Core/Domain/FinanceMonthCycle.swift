import Foundation

enum FinanceMonthCycle {
    private static func cycleDate(in month: Date, startDay: Int, calendar: Calendar) -> Date {
        let safeDay = min(max(startDay, 1), 31)
        let lastDay = calendar.range(of: .day, in: .month, for: month)?.count ?? 28
        var components = calendar.dateComponents([.year, .month], from: month)
        components.day = min(safeDay, lastDay)
        return calendar.date(from: components) ?? month
    }

    static func start(containing date: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        let currentMonthStart = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let candidate = cycleDate(in: currentMonthStart, startDay: startDay, calendar: calendar)
        guard date < candidate,
              let previousMonth = calendar.date(byAdding: .month, value: -1, to: currentMonthStart) else { return candidate }
        return cycleDate(in: previousMonth, startDay: startDay, calendar: calendar)
    }

    static func nextStart(after start: Date, startDay: Int, calendar: Calendar = .current) -> Date {
        let monthStart = calendar.dateInterval(of: .month, for: start)?.start ?? start
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        return cycleDate(in: nextMonth, startDay: startDay, calendar: calendar)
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
        func format(_ date: Date) -> String {
            let base = date.formatted(.dateTime.month(.abbreviated).day())
            return includeYear ? "\(base), \(calendar.component(.year, from: date))" : base
        }
        return "\(format(start)) – \(format(end))"
    }
}
