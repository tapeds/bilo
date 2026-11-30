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

    @Test func cycleTitleFormatsDateRangeProperly() {
        let start = date(2025, 3, 1)
        let title = FinanceMonthCycle.title(for: start, startDay: 1, includeYear: false, calendar: calendar)
        #expect(title.contains("–") || title.contains("-"))

        let titleWithYear = FinanceMonthCycle.title(for: start, startDay: 1, includeYear: true, calendar: calendar)
        #expect(titleWithYear.contains("2025"))
    }

    @Test func cycleLengthCalculationMatchesCalendarDays() {
        let start = date(2025, 1, 1)
        let nextStart = FinanceMonthCycle.nextStart(after: start, startDay: 1, calendar: calendar)
        let length = calendar.dateComponents([.day], from: start, to: nextStart).day ?? 0
        #expect(length == 31)

        let febStart = date(2025, 2, 1)
        let febNextStart = FinanceMonthCycle.nextStart(after: febStart, startDay: 1, calendar: calendar)
        let febLength = calendar.dateComponents([.day], from: febStart, to: febNextStart).day ?? 0
        #expect(febLength == 28)
    }

    @Test func previousWeekdayRuleShiftsSaturdayAndSundayToFriday() {
        let rule = CycleRule(startDay: 28, weekendRule: .previousWeekday)

        // 2026-11-28 is Saturday -> shifts to Friday 2026-11-27
        #expect(FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 11), rule: rule, calendar: calendar) == date(2026, 11, 27))
        // 2026-06-28 is Sunday -> shifts to Friday 2026-06-26
        #expect(FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 6), rule: rule, calendar: calendar) == date(2026, 6, 26))
        // 2026-12-28 is Monday -> stays 2026-12-28
        #expect(FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 12), rule: rule, calendar: calendar) == date(2026, 12, 28))

        // Containing date checks around Nov 27
        #expect(FinanceMonthCycle.start(containing: date(2026, 11, 26), rule: rule, calendar: calendar) == date(2026, 10, 28))
        #expect(FinanceMonthCycle.start(containing: date(2026, 11, 27), rule: rule, calendar: calendar) == date(2026, 11, 27))
        #expect(FinanceMonthCycle.end(after: date(2026, 10, 28), rule: rule, calendar: calendar) == date(2026, 11, 26))
        #expect(FinanceMonthCycle.nextStart(after: date(2026, 11, 27), rule: rule, calendar: calendar) == date(2026, 12, 28))
    }

    @Test func nextWeekdayRuleShiftsWeekendToMonday() {
        let rule = CycleRule(startDay: 28, weekendRule: .nextWeekday)

        // 2026-11-28 is Saturday -> shifts to Monday 2026-11-30
        #expect(FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 11), rule: rule, calendar: calendar) == date(2026, 11, 30))
        // 2026-06-28 is Sunday -> shifts to Monday 2026-06-29
        #expect(FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 6), rule: rule, calendar: calendar) == date(2026, 6, 29))
    }

    @Test func weekendShiftCrossingMonthBoundaryResolvesCleanly() {
        let rule = CycleRule(startDay: 1, weekendRule: .previousWeekday)

        // 2026-11-01 is Sunday -> shifts to Friday 2026-10-30
        let novStart = FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 11), rule: rule, calendar: calendar)
        #expect(novStart == date(2026, 10, 30))

        #expect(FinanceMonthCycle.start(containing: date(2026, 10, 29), rule: rule, calendar: calendar) == date(2026, 10, 1))
        #expect(FinanceMonthCycle.start(containing: date(2026, 10, 30), rule: rule, calendar: calendar) == date(2026, 10, 30))
        #expect(FinanceMonthCycle.nextStart(after: date(2026, 10, 30), rule: rule, calendar: calendar) == date(2026, 12, 1))
        #expect(FinanceMonthCycle.previousStart(before: date(2026, 10, 30), rule: rule, calendar: calendar) == date(2026, 10, 1))
    }

    @Test func perMonthOverrideAdjustsAdjacentCyclesWithoutGaps() {
        var rule = CycleRule(startDay: 28, weekendRule: .previousWeekday)
        // Override Dec 2026 payroll to Dec 23 (e.g. holiday early pay)
        rule.overrides["2026-12"] = "2026-12-23"

        let novStart = FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 11), rule: rule, calendar: calendar)
        let decStart = FinanceMonthCycle.startDate(for: CycleMonth(year: 2026, month: 12), rule: rule, calendar: calendar)
        #expect(novStart == date(2026, 11, 27))
        #expect(decStart == date(2026, 12, 23))

        // Nov cycle ends Dec 22, Dec cycle starts Dec 23
        #expect(FinanceMonthCycle.end(after: novStart, rule: rule, calendar: calendar) == date(2026, 12, 22))
        #expect(FinanceMonthCycle.start(containing: date(2026, 12, 22), rule: rule, calendar: calendar) == date(2026, 11, 27))
        #expect(FinanceMonthCycle.start(containing: date(2026, 12, 23), rule: rule, calendar: calendar) == date(2026, 12, 23))

        // Override bounds for Dec 2026 should be strictly between Nov 27 and Jan 28
        let bounds = FinanceMonthCycle.overrideBounds(for: CycleMonth(year: 2026, month: 12), rule: rule, calendar: calendar)
        #expect(bounds.lowerBound == date(2026, 11, 28))
        #expect(bounds.upperBound == date(2027, 1, 27))
    }

    @Test func workspaceStoresPerWorkspaceCycleRuleAndOverrides() {
        let workspace = FinanceWorkspace(name: "Personal", cycleStartDay: 28, cycleWeekendRuleRaw: CycleWeekendRule.previousWeekday.rawValue)
        workspace.setCycleOverride(for: CycleMonth(year: 2026, month: 12), date: date(2026, 12, 23), calendar: calendar)

        let rule = workspace.resolvedCycleRule(fallbackStartDay: 1)
        #expect(rule.startDay == 28)
        #expect(rule.weekendRule == .previousWeekday)
        #expect(rule.overrides["2026-12"] == "2026-12-23")

        workspace.setCycleOverride(for: CycleMonth(year: 2026, month: 12), date: nil, calendar: calendar)
        #expect(workspace.resolvedCycleRule().overrides.isEmpty)
    }

    @Test func budgetShiftCalculatorMatchesShiftsWithinCycleRange() {
        let shift = BudgetShift(
            fromCategoryName: "Shopping",
            toCategoryName: "Food",
            amount: 100_000,
            cycleStartDate: date(2026, 11, 28)
        )
        // Cycle start shifted to Nov 27, ends Dec 28
        let net = WorkspaceSnapshot.netShiftAdjustment(
            for: "Food",
            shifts: [shift],
            cycleStartDate: date(2026, 11, 27),
            cycleEndDate: date(2026, 12, 28),
            calendar: calendar
        )
        #expect(net == 100_000)
    }

    @Test func widgetSnapshotRollsOverRespectingWeekendRuleAndOverrides() {
        // Snapshot taken Nov 26, 2026; cycle starts Nov 27 due to previousWeekday rule on day 28
        let snapshot = TodayWidgetSnapshot(
            spentToday: 50_000,
            safePerDay: 100_000,
            currencyCode: "IDR",
            date: date(2026, 11, 26),
            totalBudget: 3_100_000,
            cycleExpenses: 2_000_000,
            cycleStartDay: 28,
            cycleWeekendRule: .previousWeekday,
            cycleOverrides: ["2026-12": "2026-12-23"]
        )

        // On Nov 27, a brand new cycle (Nov 27 – Dec 22 = 26 days) has started!
        let resolved = snapshot.resolved(for: date(2026, 11, 27), calendar: calendar)
        #expect(resolved.cycleExpenses == 0)
        #expect(resolved.safePerDay == Double(3_100_000 / 26))
    }
}
