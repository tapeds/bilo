//
//  FinanceMonthCycleTests.swift
//  biloTests
//

import Testing
@testable import bilo
import Foundation

struct FinanceMonthCycleTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func cycleStartsOnConfiguredDayAndMovesToPreviousMonthBeforeIt() {
        #expect(FinanceMonthCycle.start(containing: date(2025, 3, 14), startDay: 15, calendar: calendar) == date(2025, 2, 15))
        #expect(FinanceMonthCycle.start(containing: date(2025, 3, 15), startDay: 15, calendar: calendar) == date(2025, 3, 15))
    }

    @Test func cycleClampsStartDayToTheLastDayOfShortMonths() {
        #expect(FinanceMonthCycle.start(containing: date(2025, 2, 27), startDay: 31, calendar: calendar) == date(2025, 1, 31))
        #expect(FinanceMonthCycle.nextStart(after: date(2025, 1, 31), startDay: 31, calendar: calendar) == date(2025, 2, 28))
        #expect(FinanceMonthCycle.start(containing: date(2024, 2, 29), startDay: 31, calendar: calendar) == date(2024, 2, 29))
    }

    @Test func cycleStartDayIsBoundedToValidCalendarDays() {
        #expect(FinanceMonthCycle.start(containing: date(2025, 3, 10), startDay: 0, calendar: calendar) == date(2025, 3, 1))
        #expect(FinanceMonthCycle.start(containing: date(2025, 3, 10), startDay: 99, calendar: calendar) == date(2025, 2, 28))
    }

    @Test func cycleContainsStartAndExcludesNextStart() {
        let start = date(2025, 1, 31)
        let nextStart = date(2025, 2, 28)

        #expect(FinanceMonthCycle.contains(start, cycleStarting: start, startDay: 31, calendar: calendar))
        #expect(FinanceMonthCycle.contains(date(2025, 2, 27), cycleStarting: start, startDay: 31, calendar: calendar))
        #expect(!FinanceMonthCycle.contains(nextStart, cycleStarting: start, startDay: 31, calendar: calendar))
        #expect(FinanceMonthCycle.end(after: start, startDay: 31, calendar: calendar) == date(2025, 2, 27))
    }

}
