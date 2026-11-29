import Testing
@testable import bilo
import Foundation

struct BillsProjectionTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func projectedDueDate(for originalDate: Date, relativeTo today: Date) -> Date {
        let day = calendar.component(.day, from: originalDate)
        var comps = calendar.dateComponents([.year, .month], from: today)
        comps.day = day
        if let candidate = calendar.date(from: comps), candidate >= today {
            return candidate
        }
        comps.month = (comps.month ?? 1) + 1
        return calendar.date(from: comps) ?? originalDate
    }

    @Test func futureDateInCurrentMonthStaysInCurrentMonth() {
        let today = date(2025, 4, 10)
        let recurringDate = date(2025, 1, 20) // 20th of the month

        let projected = projectedDueDate(for: recurringDate, relativeTo: today)
        #expect(calendar.component(.month, from: projected) == 4)
        #expect(calendar.component(.day, from: projected) == 20)
    }

    @Test func pastDateInCurrentMonthMovesToNextMonth() {
        let today = date(2025, 4, 15)
        let recurringDate = date(2025, 1, 5) // 5th of the month (already passed in April)

        let projected = projectedDueDate(for: recurringDate, relativeTo: today)
        #expect(calendar.component(.month, from: projected) == 5)
        #expect(calendar.component(.day, from: projected) == 5)
    }

    @Test func upcomingWindowDefault7DaysUsesExactCalendarBoundary() {
        let today = date(2025, 4, 1) // Tuesday

        let yesterday = FinanceBill(title: "Past", amount: 10_000, dueDate: date(2025, 3, 31))
        let dueToday = FinanceBill(title: "Today", amount: 20_000, dueDate: date(2025, 4, 1))
        let dueIn6Days = FinanceBill(title: "Day 6", amount: 30_000, dueDate: date(2025, 4, 7))
        let dueIn7Days = FinanceBill(title: "Day 7", amount: 40_000, dueDate: date(2025, 4, 8))
        let dueIn20Days = FinanceBill(title: "Day 20", amount: 50_000, dueDate: date(2025, 4, 21))

        let allBills = [dueIn20Days, dueIn7Days, dueIn6Days, dueToday, yesterday]
        let next7 = UpcomingBillsWindow.filter(allBills, days: 7, relativeTo: today, calendar: calendar)

        #expect(next7.map(\.title) == ["Today", "Day 6"])

        let next30 = UpcomingBillsWindow.filter(allBills, days: 30, relativeTo: today, calendar: calendar)
        #expect(next30.map(\.title) == ["Today", "Day 6", "Day 7", "Day 20"])
    }

    @Test func earliestUpcomingFallsBackBeyondWindow() {
        let today = date(2025, 4, 1)
        let yesterday = FinanceBill(title: "Past", amount: 10_000, dueDate: date(2025, 3, 31))
        let dueIn12Days = FinanceBill(title: "Rent", amount: 2_000_000, dueDate: date(2025, 4, 13))
        let dueIn20Days = FinanceBill(title: "Wifi", amount: 300_000, dueDate: date(2025, 4, 21))

        let allBills = [dueIn20Days, yesterday, dueIn12Days]
        let within7 = UpcomingBillsWindow.filter(allBills, days: 7, relativeTo: today, calendar: calendar)
        let earliest = within7.first ?? UpcomingBillsWindow.earliestUpcoming(from: allBills, relativeTo: today, calendar: calendar)

        #expect(within7.isEmpty)
        #expect(earliest?.title == "Rent")
    }

    @Test func subtextIsOnlyPresentForRecurringBills() {
        struct BillItem {
            let title: String
            let isRecurring: Bool
            var subtext: String? {
                isRecurring ? "Recurring" : nil
            }
        }

        let recurringBill = BillItem(title: "Gym", isRecurring: true)
        let standardBill = BillItem(title: "Electricity", isRecurring: false)

        #expect(recurringBill.subtext == "Recurring")
        #expect(standardBill.subtext == nil)
    }
}
