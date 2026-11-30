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
        #expect(loaded.cycleExpenses == 0)
        #expect(loaded.cycleStartDay == 1)
    }

    @Test func snapshotAutomaticallyResetsOnNextDayWithoutOpeningApp() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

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

        let sameDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Evening, calendar: calendar)
        #expect(sameDaySnapshot.spentToday == 150_000)
        #expect(Int(sameDaySnapshot.safePerDay) == 2_150_000 / 21)

        let nextDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov11Midnight, calendar: calendar)
        #expect(nextDaySnapshot.spentToday == 0)
        #expect(Int(nextDaySnapshot.safePerDay) == 100_000)
    }

    @Test func safeToSpendDoesNotChangeWhenLoggingExpensesToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10Morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 9, minute: 0)))
        let nov10Lunch = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12, minute: 30)))
        let nov10Dinner = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 19, minute: 0)))

        let categories = [
            FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_100_000)
        ]
        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: [],
            categories: categories,
            preferences: preferences,
            referenceDate: nov10Morning,
            calendar: calendar
        )
        let morningSnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Morning, calendar: calendar)
        #expect(morningSnapshot.spentToday == 0)
        #expect(Int(morningSnapshot.safePerDay) == 2_100_000 / 21)

        let lunchTx = FinanceTransaction(title: "Lunch", amount: 40_000, type: "Expense", accountName: "Cash", categoryName: "Food", date: nov10Lunch)
        TodayWidgetDataManager.shared.update(
            transactions: [lunchTx],
            categories: categories,
            preferences: preferences,
            referenceDate: nov10Lunch,
            calendar: calendar
        )
        let lunchSnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Lunch, calendar: calendar)
        #expect(lunchSnapshot.spentToday == 40_000)
        #expect(Int(lunchSnapshot.safePerDay) == 100_000)

        let dinnerTx = FinanceTransaction(title: "Dinner", amount: 30_000, type: "Expense", accountName: "Cash", categoryName: "Food", date: nov10Dinner)
        TodayWidgetDataManager.shared.update(
            transactions: [lunchTx, dinnerTx],
            categories: categories,
            preferences: preferences,
            referenceDate: nov10Dinner,
            calendar: calendar
        )
        let dinnerSnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Dinner, calendar: calendar)
        #expect(dinnerSnapshot.spentToday == 70_000)
        #expect(Int(dinnerSnapshot.safePerDay) == 100_000)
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
        #expect(Int(resolvedForNewCycle.safePerDay) == 100_000)
    }

    @Test func snapshotCalculatesScheduledExpensesOnNextDayFromFutureTransactionsAndBills() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10Evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 18, minute: 30)))
        let nov11Midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 0, minute: 0)))
        let nov11Afternoon = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 14, minute: 0)))

        let transactions = [
            FinanceTransaction(
                title: "Nov 10 Dinner",
                amount: 100_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food",
                date: nov10Evening
            ),
            FinanceTransaction(
                title: "Nov 11 Pre-booked Train",
                amount: 60_000,
                type: "Expense",
                accountName: "Bank",
                categoryName: "Transport",
                date: nov11Afternoon
            )
        ]

        let bills = [
            FinanceBill(
                title: "Internet Subscription",
                amount: 90_000,
                dueDate: nov11Midnight,
                frequency: "Monthly",
                categoryName: "Utilities",
                accountName: "Bank"
            )
        ]

        let categories = [
            FinanceCategory(name: "Food", icon: "fork.knife", budget: 1_500_000),
            FinanceCategory(name: "Transport", icon: "car.fill", budget: 1_000_000),
            FinanceCategory(name: "Utilities", icon: "bolt.fill", budget: 500_000)
        ]
        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: transactions,
            categories: categories,
            bills: bills,
            preferences: preferences,
            referenceDate: nov10Evening,
            calendar: calendar
        )

        let sameDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10Evening, calendar: calendar)
        #expect(sameDaySnapshot.spentToday == 100_000)

        let nextDaySnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov11Midnight, calendar: calendar)
        #expect(nextDaySnapshot.spentToday == 150_000)
    }

    @Test func snapshotRollsForwardIntermediateExpensesAcrossMultipleDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10Evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 18, minute: 30)))
        let nov11Midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 0, minute: 0)))
        let nov12Midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 0, minute: 0)))

        let bills = [
            FinanceBill(
                title: "Nov 11 Bill",
                amount: 100_000,
                dueDate: nov11Midnight,
                frequency: "Monthly"
            ),
            FinanceBill(
                title: "Nov 12 Bill",
                amount: 50_000,
                dueDate: nov12Midnight,
                frequency: "Monthly"
            )
        ]

        let categories = [
            FinanceCategory(name: "General", icon: "tag", budget: 3_000_000)
        ]
        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: [],
            categories: categories,
            bills: bills,
            preferences: preferences,
            referenceDate: nov10Evening,
            calendar: calendar
        )

        let day1Snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov11Midnight, calendar: calendar)
        #expect(day1Snapshot.spentToday == 100_000)
        #expect(Int(day1Snapshot.safePerDay) == 150_000)

        let day2Snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov12Midnight, calendar: calendar)
        #expect(day2Snapshot.spentToday == 50_000)
        #expect(day2Snapshot.cycleExpenses == 100_000)
        #expect(Int(day2Snapshot.safePerDay) == 2_900_000 / 19)
    }

    @Test func projectBillAmountsProjectsWeeklyBillsAccurately() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 0, minute: 0)))
        let nov12 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 0, minute: 0)))

        let weeklyBill = FinanceBill(
            title: "Weekly Grocery",
            amount: 40_000,
            dueDate: nov12,
            frequency: "Weekly"
        )

        let projections = TodayWidgetDataManager.projectBillAmounts(
            bills: [weeklyBill],
            from: nov10,
            days: 14,
            calendar: calendar
        )

        let nov12Key = TodayWidgetSnapshot.dayKey(for: nov12, calendar: calendar)
        let nov19 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 0, minute: 0)))
        let nov19Key = TodayWidgetSnapshot.dayKey(for: nov19, calendar: calendar)

        #expect(projections[nov12Key] == 40_000)
        #expect(projections[nov19Key] == 40_000)
    }

    @Test func trackedCategoriesAreIncludedInSnapshotAndCalculateTodaySpend() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12, minute: 0)))

        let transactions = [
            FinanceTransaction(
                title: "Groceries",
                amount: 75_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food",
                date: nov10
            ),
            FinanceTransaction(
                title: "Train",
                amount: 25_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Transport",
                date: nov10
            ),
            FinanceTransaction(
                title: "Gadget",
                amount: 200_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Shopping",
                date: nov10
            )
        ]

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000, colorName: "coral", trackInSafeToSpend: true)
        let transport = FinanceCategory(name: "Transport", icon: "car.fill", budget: 1_000_000, colorName: "blue", trackInSafeToSpend: true)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000, colorName: "mint", trackInSafeToSpend: false)

        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: transactions,
            categories: [food, transport, shopping],
            preferences: preferences,
            referenceDate: nov10,
            calendar: calendar
        )

        let snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10, calendar: calendar)
        let tracked = try #require(snapshot.trackedCategories)

        #expect(tracked.count == 2)
        #expect(snapshot.spentToday == 100_000)
        #expect(snapshot.totalBudget == 3_000_000)
        #expect(Int(snapshot.safePerDay) == 3_000_000 / 21)

        let foodItem = try #require(tracked.first { $0.name == "Food" })
        #expect(foodItem.spentToday == 75_000)
        #expect(foodItem.budget == 2_000_000)
        #expect(foodItem.colorName == "coral")

        let transportItem = try #require(tracked.first { $0.name == "Transport" })
        #expect(transportItem.spentToday == 25_000)
        #expect(transportItem.budget == 1_000_000)
        #expect(transportItem.colorName == "blue")
    }

    @Test func trackedCategoryOverspendRecalculatesLowerOnNextDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov10 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12, minute: 0)))
        let nov11 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 8, minute: 0)))

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_100_000, colorName: "coral", trackInSafeToSpend: true)
        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        let heavySpend = FinanceTransaction(
            title: "Fancy Dinner",
            amount: 300_000,
            type: "Expense",
            accountName: "Cash",
            categoryName: "Food",
            date: nov10
        )

        TodayWidgetDataManager.shared.update(
            transactions: [heavySpend],
            categories: [food],
            preferences: preferences,
            referenceDate: nov10,
            calendar: calendar
        )

        let day1Snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov10, calendar: calendar)
        #expect(day1Snapshot.spentToday == 300_000)
        #expect(Int(day1Snapshot.safePerDay) == 100_000)

        let day2Snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: nov11, calendar: calendar)
        #expect(day2Snapshot.spentToday == 0)
        #expect(Int(day2Snapshot.safePerDay) == 90_000)
    }
}
