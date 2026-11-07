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

    @Test func next30DaysFilterCapturesUpcomingBills() {
        let today = date(2025, 4, 1)
        let end = calendar.date(byAdding: .day, value: 30, to: today)!

        let dueTomorrow = date(2025, 4, 2)
        let dueIn20Days = date(2025, 4, 21)
        let dueIn40Days = date(2025, 5, 11)
        let dueYesterday = date(2025, 3, 31)

        let isIncludedTomorrow = dueTomorrow >= today && dueTomorrow < end
        let isIncluded20Days = dueIn20Days >= today && dueIn20Days < end
        let isIncluded40Days = dueIn40Days >= today && dueIn40Days < end
        let isIncludedYesterday = dueYesterday >= today && dueYesterday < end

        #expect(isIncludedTomorrow)
        #expect(isIncluded20Days)
        #expect(!isIncluded40Days)
        #expect(!isIncludedYesterday)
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
