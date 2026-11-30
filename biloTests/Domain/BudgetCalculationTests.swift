import Testing
@testable import bilo
import Foundation

struct BudgetCalculationTests {
    @Test func budgetRemainingAndDailyAverageCalculations() {
        let budgetLimit = 3_000_000
        let spent = 1_200_000
        let remaining = max(budgetLimit - spent, 0)
        #expect(remaining == 1_800_000)

        let elapsedDays = 12
        let dailyAverage = spent / max(elapsedDays, 1)
        #expect(dailyAverage == 100_000)

        let daysRemaining = 18
        let safePerDay = remaining / max(daysRemaining, 1)
        #expect(safePerDay == 100_000)
    }

    @Test func overPaceCalculationDetectsSpendingAheadOfSchedule() {
        let budgetLimit = 3_000_000
        let cycleLength = 30
        let elapsedDays = 10

        let expectedSpend = budgetLimit * elapsedDays / cycleLength
        #expect(expectedSpend == 1_000_000)

        let spentAhead = 1_500_000
        let overPaceAhead = max(spentAhead - expectedSpend, 0)
        #expect(overPaceAhead == 500_000)

        let spentBehind = 800_000
        let overPaceBehind = max(spentBehind - expectedSpend, 0)
        #expect(overPaceBehind == 0)
    }

    @Test func safeToSpendDaysFractionReflectsCycleProgress() {
        let cycleLength = 30
        let daysRemaining = 20

        let daysFraction = min(max(Double(daysRemaining) / Double(cycleLength), 0.0), 1.0)
        #expect(abs(daysFraction - (20.0 / 30.0)) < 0.001)

        let zeroFraction = min(max(Double(0) / Double(cycleLength), 0.0), 1.0)
        #expect(zeroFraction == 0.0)

        let fullFraction = min(max(Double(30) / Double(cycleLength), 0.0), 1.0)
        #expect(fullFraction == 1.0)
    }

    @Test func headroomCalculationCorrectlyComparesSafeVsAveragePace() {
        let safePerDay = 150_000
        let dailyAverage = 100_000

        let hasHeadroom = safePerDay >= dailyAverage
        #expect(hasHeadroom)

        let paceDifference = abs(safePerDay - dailyAverage)
        #expect(paceDifference == 50_000)

        let lowSafePerDay = 80_000
        let overPaceHeadroom = lowSafePerDay >= dailyAverage
        #expect(!overPaceHeadroom)
        #expect(abs(lowSafePerDay - dailyAverage) == 20_000)

        let zeroBudget = 0
        let isZeroBudgetNeutral = (zeroBudget == 0)
        #expect(isZeroBudgetNeutral)

        let equalSafePerDay = 100_000
        let isEqualPaceNeutral = abs(equalSafePerDay - dailyAverage) == 0
        #expect(isEqualPaceNeutral)
    }

    @Test func budgetHealthEvaluatesRealOverspendingWithoutLinearPace() {
        let budgetLimit = 3_000_000

        let healthy = BudgetHealth.evaluate(
            spent: 2_000_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(healthy == .healthy)
        #expect(healthy.color == Palette.green)

        let exact = BudgetHealth.evaluate(
            spent: 2_500_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(exact == .atLimit)
        #expect(exact.color == Palette.yellow)

        let exactWithCategoryOver = BudgetHealth.evaluate(
            spent: 2_500_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 1
        )
        #expect(exactWithCategoryOver == .atLimit)
        #expect(exactWithCategoryOver.color == Palette.yellow)

        let categoryOver = BudgetHealth.evaluate(
            spent: 1_500_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 1
        )
        #expect(categoryOver == .categoryOver)
        #expect(categoryOver.color == Palette.yellow)

        let overWithBills = BudgetHealth.evaluate(
            spent: 2_600_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(overWithBills == .overBudget)
        #expect(overWithBills.color == Palette.coral)

        let overSpent = BudgetHealth.evaluate(
            spent: 3_200_000,
            upcomingBills: 0,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 2
        )
        #expect(overSpent == .overBudget)
        #expect(overSpent.color == Palette.coral)

        let noBudget = BudgetHealth.evaluate(
            spent: 500_000,
            upcomingBills: 200_000,
            budgetLimit: 0,
            overBudgetCategoryCount: 0
        )
        #expect(noBudget == .healthy)
    }

    @Test func upcomingBillsTotalCountsUnpaidCycleOccurrencesAndSkipsToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d))!
        }

        let today = date(2026, 11, 10)
        let nextCycle = date(2026, 12, 1)

        let dueToday = FinanceBill(title: "Internet", amount: 300_000, dueDate: date(2026, 11, 10), frequency: "Monthly")
        let monthlyInCycle = FinanceBill(title: "Rent", amount: 2_000_000, dueDate: date(2026, 11, 20), frequency: "Monthly")
        let weeklyInCycle = FinanceBill(title: "Gym", amount: 100_000, dueDate: date(2026, 11, 15), frequency: "Weekly")
        let nextCycleBill = FinanceBill(title: "Next Month", amount: 500_000, dueDate: date(2026, 12, 1), frequency: "Monthly")

        let total = WorkspaceSnapshot.upcomingBillsTotal(
            bills: [dueToday, monthlyInCycle, weeklyInCycle, nextCycleBill],
            relativeTo: today,
            cycleEnd: nextCycle,
            calendar: calendar
        )

        #expect(total == 2_300_000)
    }

    @Test func netWorthHistoryZeroAssetsReturnsAllZerosAndFlatTrend() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let asOf = calendar.date(from: DateComponents(year: 2026, month: 11, day: 5))!

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: 0,
            cycleStart: start,
            transactions: [],
            asOf: asOf,
            calendar: calendar
        )

        #expect(history.count == 5)
        #expect(history.allSatisfy { $0 == 0 })
        #expect(NetWorthHistoryCalculator.trend(for: history) == .flat)
    }

    @Test func netWorthHistoryUnchangedAssetsReturnsFlatLine() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let asOf = calendar.date(from: DateComponents(year: 2026, month: 11, day: 4))!

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: 2_500_000,
            cycleStart: start,
            transactions: [],
            asOf: asOf,
            calendar: calendar
        )

        #expect(history == [2_500_000, 2_500_000, 2_500_000, 2_500_000])
        #expect(NetWorthHistoryCalculator.trend(for: history) == .flat)
    }

    @Test func netWorthHistoryWithExpensesShowsDownwardTrend() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        let asOf = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!

        let tx = FinanceTransaction(
            title: "Shopping",
            amount: 500_000,
            type: "Expense",
            accountName: "Bank",
            categoryName: "Shopping",
            date: day2
        )

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: 1_000_000,
            cycleStart: start,
            transactions: [tx],
            asOf: asOf,
            calendar: calendar
        )

        #expect(history == [1_500_000, 1_000_000, 1_000_000])
        #expect(NetWorthHistoryCalculator.trend(for: history) == .down)
    }

    @Test func netWorthHistoryWithIncomeShowsUpwardTrend() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        let asOf = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!

        let tx = FinanceTransaction(
            title: "Salary",
            amount: 2_000_000,
            type: "Income",
            accountName: "Bank",
            categoryName: "Salary",
            date: day2
        )

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: 3_000_000,
            cycleStart: start,
            transactions: [tx],
            asOf: asOf,
            calendar: calendar
        )

        #expect(history == [1_000_000, 3_000_000, 3_000_000])
        #expect(NetWorthHistoryCalculator.trend(for: history) == .up)
    }

    @Test func cashFlowRatioEdgeCases() {
        func inFraction(income: Int, expenses: Int) -> Double {
            guard income > 0 && expenses > 0 else { return income > 0 ? 1.0 : 0.0 }
            let total = Double(income + expenses)
            return min(max(Double(income) / total, 0.05), 0.95)
        }

        #expect(inFraction(income: 0, expenses: 500_000) == 0.0)

        #expect(inFraction(income: 1_000_000, expenses: 0) == 1.0)

        #expect(inFraction(income: 0, expenses: 0) == 0.0)

        #expect(inFraction(income: 500_000, expenses: 500_000) == 0.50)

        #expect(inFraction(income: 10_000_000, expenses: 1_000) == 0.95)

        #expect(inFraction(income: 1_000, expenses: 10_000_000) == 0.05)
    }

    @Test func budgetShiftAdjustsEffectiveCategoryBudgetForCurrentCycle() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let dec1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000)

        let shiftNov = BudgetShift(
            fromCategoryName: "Shopping",
            toCategoryName: "Food",
            amount: 300_000,
            date: nov1,
            cycleStartDate: nov1
        )

        let shiftDec = BudgetShift(
            fromCategoryName: "Food",
            toCategoryName: "Shopping",
            amount: 500_000,
            date: dec1,
            cycleStartDate: dec1
        )

        let shifts = [shiftNov, shiftDec]

        let foodEffectiveNov = WorkspaceSnapshot.effectiveBudget(for: food, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let shoppingEffectiveNov = WorkspaceSnapshot.effectiveBudget(for: shopping, shifts: shifts, cycleStartDate: nov1, calendar: calendar)

        #expect(foodEffectiveNov == 2_300_000)
        #expect(shoppingEffectiveNov == 700_000)
        #expect(foodEffectiveNov + shoppingEffectiveNov == food.budget + shopping.budget)
    }

    @Test func budgetShiftSplitAcrossMultipleCategoriesConservesAndCalculatesProperly() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000)
        let entertainment = FinanceCategory(name: "Entertainment", icon: "tv", budget: 800_000)

        let shift1 = BudgetShift(fromCategoryName: "Shopping", toCategoryName: "Food", amount: 300_000, date: nov1, cycleStartDate: nov1)
        let shift2 = BudgetShift(fromCategoryName: "Entertainment", toCategoryName: "Food", amount: 200_000, date: nov1, cycleStartDate: nov1)

        let shifts = [shift1, shift2]

        let foodEffective = WorkspaceSnapshot.effectiveBudget(for: food, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let shoppingEffective = WorkspaceSnapshot.effectiveBudget(for: shopping, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let entertainmentEffective = WorkspaceSnapshot.effectiveBudget(for: entertainment, shifts: shifts, cycleStartDate: nov1, calendar: calendar)

        #expect(foodEffective == 2_500_000)
        #expect(shoppingEffective == 700_000)
        #expect(entertainmentEffective == 600_000)

        let totalOriginal = food.budget + shopping.budget + entertainment.budget
        let totalEffective = foodEffective + shoppingEffective + entertainmentEffective
        #expect(totalEffective == totalOriginal)
    }
}
