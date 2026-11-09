import Testing
@testable import bilo
import Foundation

@Suite(.serialized)
struct TodayWidgetTests {
    @Test func snapshotDefaultInitialization() {
        let snapshot = TodayWidgetSnapshot(
            spentToday: 150_000,
            safePerDay: 300_000,
            currencyCode: "IDR"
        )

        #expect(snapshot.spentToday == 150_000)
        #expect(snapshot.safePerDay == 300_000)
        #expect(snapshot.currencyCode == "IDR")
    }

    @Test func snapshotCodableRoundtrip() throws {
        let wsId = UUID()
        let original = TodayWidgetSnapshot(
            spentToday: 240_000,
            safePerDay: 400_000,
            currencyCode: "IDR",
            date: Date(timeIntervalSince1970: 1700000000),
            workspaceColorName: "rose",
            workspaceId: wsId
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TodayWidgetSnapshot.self, from: data)

        #expect(decoded.spentToday == original.spentToday)
        #expect(decoded.safePerDay == original.safePerDay)
        #expect(decoded.currencyCode == original.currencyCode)
        #expect(decoded.date == original.date)
        #expect(decoded.workspaceColorName == original.workspaceColorName)
        #expect(decoded.workspaceId == original.workspaceId)
    }

    @Test func formatterFormatsCurrencyAndNumbers() {
        #expect(TodayWidgetFormatter.formatCompactCurrency(0, code: "IDR") == "Rp 0")
        #expect(TodayWidgetFormatter.formatCompactCurrency(850, code: "USD") == "$ 850")
        #expect(TodayWidgetFormatter.formatCompactCurrency(15_000, code: "IDR") == "Rp 15k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(340_000, code: "IDR") == "Rp 340k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(1_500_000, code: "IDR") == "Rp 1.5m")
        #expect(TodayWidgetFormatter.formatCompactCurrency(25_000_000, code: "IDR") == "Rp 25m")
        #expect(TodayWidgetFormatter.formatCompactCurrency(2_500_000_000, code: "IDR") == "Rp 2.5b")
    }

    @Test func formatterHandlesNegativeNumbers() {
        #expect(TodayWidgetFormatter.formatCompactCurrency(-50_000, code: "IDR") == "−Rp 50k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(-1_200_000, code: "USD") == "−$ 1.2m")
    }

    @Test func pacePercentageCalculations() {
        let underSnapshot = TodayWidgetSnapshot(spentToday: 340_000, safePerDay: 500_000)
        let underPercentage = Int(round((underSnapshot.spentToday / underSnapshot.safePerDay) * 100))
        #expect(underPercentage == 68)

        let overSnapshot = TodayWidgetSnapshot(spentToday: 650_000, safePerDay: 500_000)
        let overPercentage = Int(round((overSnapshot.spentToday / overSnapshot.safePerDay) * 100))
        #expect(overPercentage == 130)

        let zeroSnapshot = TodayWidgetSnapshot(spentToday: 0, safePerDay: 500_000)
        let zeroPercentage = Int(round((zeroSnapshot.spentToday / zeroSnapshot.safePerDay) * 100))
        #expect(zeroPercentage == 0)
    }

    @Test func dataManagerUpdatesSnapshotFromModels() {
        let transactions = [
            FinanceTransaction(
                title: "Morning Coffee",
                amount: 35_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food & Drinks",
                date: .now
            ),
            FinanceTransaction(
                title: "Lunch Bento",
                amount: 65_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food & Drinks",
                date: .now
            ),
            FinanceTransaction(
                title: "Salary",
                amount: 10_000_000,
                type: "Income",
                accountName: "Savings",
                categoryName: "Income",
                date: .now
            )
        ]

        let categories = [
            FinanceCategory(name: "Food & Drinks", icon: "fork.knife", budget: 3_000_000),
            FinanceCategory(name: "Transport", icon: "car.fill", budget: 1_000_000)
        ]

        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: transactions,
            categories: categories,
            preferences: preferences
        )

        let loaded = TodayWidgetDataManager.shared.loadSnapshot()
        #expect(loaded.spentToday == 100_000)
        #expect(loaded.currencyCode == "IDR")
        #expect(loaded.safePerDay > 0)
        #expect(loaded.totalBudget == 4_000_000)
        #expect(loaded.cycleExpenses == 100_000)
        #expect(loaded.cycleStartDay == 1)
    }

    @Test func snapshotAutomaticallyResetsOnNextDayWithoutOpeningApp() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        // Suppose last app sync was on Nov 10, 2026 at 18:30 (20 days remaining in Nov cycle: Nov 10..Nov 30 = 21 days)
        let nov10Evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 18, minute: 30)))
        let nov11Midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 0, minute: 0)))

        let transactions = [
            FinanceTransaction(
                title: "Dinner",
                amount: 150_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food",
                date: nov10Evening
            )
        ]
        let categories = [
            FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_150_000)
        ]
        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: transactions,
            categories: categories,
            preferences: preferences,
            referenceDate: nov10Evening,
            calendar: calendar
        )

        // Same day check (Nov 10)
        let sameDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Evening, calendar: calendar)
        #expect(sameDaySnapshot.spentToday == 150_000)
        // Remaining budget = 2,150,000 - 150,000 = 2,000,000 across 21 days (Nov 10 to Dec 1) -> 95,238/day
        #expect(Int(sameDaySnapshot.safePerDay) == 2_000_000 / 21)

        // Next day at 00:00 (Nov 11) WITHOUT opening the app
        let nextDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov11Midnight, calendar: calendar)
        #expect(nextDaySnapshot.spentToday == 0)
        // Remaining budget = 2,000,000 across 20 days (Nov 11 to Dec 1) -> 100,000/day
        #expect(Int(nextDaySnapshot.safePerDay) == 100_000)
    }

    @Test func snapshotResetsCycleExpensesWhenCrossingIntoNewCycleWithoutOpeningApp() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov30Night = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 22, minute: 0)))
        let dec1Midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 0, minute: 0)))

        let snapshotOnLastDayOfCycle = TodayWidgetSnapshot(
            spentToday: 250_000,
            safePerDay: 300_000,
            currencyCode: "IDR",
            date: nov30Night,
            totalBudget: 3_100_000,
            cycleExpenses: 2_800_000,
            cycleStartDay: 1
        )

        let resolvedForNewCycle = snapshotOnLastDayOfCycle.resolved(for: dec1Midnight, calendar: calendar)
        #expect(resolvedForNewCycle.spentToday == 0)
        #expect(resolvedForNewCycle.cycleExpenses == 0)
        // Dec has 31 days, and new cycle starts fresh with 0 expenses: 3,100,000 / 31 = 100,000
        #expect(Int(resolvedForNewCycle.safePerDay) == 100_000)
    }
}
