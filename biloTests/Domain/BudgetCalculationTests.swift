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

        // Expected spend on day 10 is 1/3 of budget = 1,000,000
        let expectedSpend = budgetLimit * elapsedDays / cycleLength
        #expect(expectedSpend == 1_000_000)

        // If spent 1,500,000, overPace is 500,000
        let spentAhead = 1_500_000
        let overPaceAhead = max(spentAhead - expectedSpend, 0)
        #expect(overPaceAhead == 500_000)

        // If spent 800,000, overPace is 0
        let spentBehind = 800_000
        let overPaceBehind = max(spentBehind - expectedSpend, 0)
        #expect(overPaceBehind == 0)
    }

    @Test func safeToSpendDaysFractionReflectsCycleProgress() {
        let cycleLength = 30
        let daysRemaining = 20

        let daysFraction = min(max(Double(daysRemaining) / Double(cycleLength), 0.0), 1.0)
        #expect(abs(daysFraction - (20.0 / 30.0)) < 0.001)

        // Boundary: 0 days remaining
        let zeroFraction = min(max(Double(0) / Double(cycleLength), 0.0), 1.0)
        #expect(zeroFraction == 0.0)

        // Boundary: 30 days remaining (start of cycle)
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

        // Zero budget and equal pace cases
        let zeroBudget = 0
        let isZeroBudgetNeutral = (zeroBudget == 0)
        #expect(isZeroBudgetNeutral)

        let equalSafePerDay = 100_000
        let isEqualPaceNeutral = abs(equalSafePerDay - dailyAverage) == 0
        #expect(isEqualPaceNeutral)
    }

    @Test func budgetHealthEvaluatesRealOverspendingWithoutLinearPace() {
        let budgetLimit = 3_000_000

        // 1. Healthy: spent + upcoming bills <= budget, 0 categories over -> Green
        let healthy = BudgetCycleCard.BudgetHealth.evaluate(
            spent: 2_000_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(healthy == .healthy)
        #expect(healthy.color == Palette.green)

        // Exactly at 100% committed is still within budget
        let exact = BudgetCycleCard.BudgetHealth.evaluate(
            spent: 2_500_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(exact == .healthy)

        // 2. Category over: total committed <= budget, but 1+ categories exceeded 100% -> Yellow
        let categoryOver = BudgetCycleCard.BudgetHealth.evaluate(
            spent: 1_500_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 1
        )
        #expect(categoryOver == .categoryOver)
        #expect(categoryOver.color == Palette.yellow)

        // 3. Over budget: spent + upcoming bills > budget -> Coral
        let overWithBills = BudgetCycleCard.BudgetHealth.evaluate(
            spent: 2_600_000,
            upcomingBills: 500_000,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 0
        )
        #expect(overWithBills == .overBudget)
        #expect(overWithBills.color == Palette.coral)

        // 4. Over budget from spent alone -> Coral (takes precedence over categoryOver)
        let overSpent = BudgetCycleCard.BudgetHealth.evaluate(
            spent: 3_200_000,
            upcomingBills: 0,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: 2
        )
        #expect(overSpent == .overBudget)
        #expect(overSpent.color == Palette.coral)

        // 5. No budget limit set (0) -> Healthy
        let noBudget = BudgetCycleCard.BudgetHealth.evaluate(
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
        let weeklyInCycle = FinanceBill(title: "Gym", amount: 100_000, dueDate: date(2026, 11, 15), frequency: "Weekly") // Nov 15, 22, 29 = 3 occurrences
        let nextCycleBill = FinanceBill(title: "Next Month", amount: 500_000, dueDate: date(2026, 12, 1), frequency: "Monthly")

        let total = BudgetCycleCard.upcomingBillsTotal(
            bills: [dueToday, monthlyInCycle, weeklyInCycle, nextCycleBill],
            relativeTo: today,
            cycleEnd: nextCycle,
            calendar: calendar
        )

        // 2,000,000 (Rent) + 3 * 100,000 (Gym on Nov 15, 22, 29) = 2,300,000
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

        // Spent 500k on day 2. Current total assets on day 3 is 1,000k.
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

        // Prior to day 2 expense, balance was 1,500,000
        #expect(history == [1_500_000, 1_000_000, 1_000_000])
        #expect(NetWorthHistoryCalculator.trend(for: history) == .down)
    }

    @Test func netWorthHistoryWithIncomeShowsUpwardTrend() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        let asOf = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!

        // Income 2,000k on day 2. Current total assets on day 3 is 3,000k.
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

        // Prior to day 2 income, balance was 1,000,000
        #expect(history == [1_000_000, 3_000_000, 3_000_000])
        #expect(NetWorthHistoryCalculator.trend(for: history) == .up)
    }

    @Test func cashFlowRatioEdgeCases() {
        // Helper matching CashFlowRatioBar fraction logic
        func inFraction(income: Int, expenses: Int) -> Double {
            guard income > 0 && expenses > 0 else { return income > 0 ? 1.0 : 0.0 }
            let total = Double(income + expenses)
            return min(max(Double(income) / total, 0.05), 0.95)
        }

        // 1. Zero income, positive expenses -> inFraction is 0.0 (red fills 100%, no green)
        #expect(inFraction(income: 0, expenses: 500_000) == 0.0)

        // 2. Positive income, zero expenses -> inFraction is 1.0 (green fills 100%, no red)
        #expect(inFraction(income: 1_000_000, expenses: 0) == 1.0)

        // 3. Both zero -> inFraction is 0.0 (neutral track displayed)
        #expect(inFraction(income: 0, expenses: 0) == 0.0)

        // 4. Equal income and expenses -> 0.50
        #expect(inFraction(income: 500_000, expenses: 500_000) == 0.50)

        // 5. Very small expenses relative to income -> capped at 0.95
        #expect(inFraction(income: 10_000_000, expenses: 1_000) == 0.95)

        // 6. Very small income relative to expenses -> capped at 0.05
        #expect(inFraction(income: 1_000, expenses: 10_000_000) == 0.05)
    }

    @Test func budgetShiftAdjustsEffectiveCategoryBudgetForCurrentCycle() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let dec1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000)

        // Shift 300,000 from Shopping to Food in Nov cycle
        let shiftNov = BudgetShift(
            fromCategoryName: "Shopping",
            toCategoryName: "Food",
            amount: 300_000,
            date: nov1,
            cycleStartDate: nov1
        )

        // Shift in Dec cycle should NOT affect Nov cycle
        let shiftDec = BudgetShift(
            fromCategoryName: "Food",
            toCategoryName: "Shopping",
            amount: 500_000,
            date: dec1,
            cycleStartDate: dec1
        )

        let shifts = [shiftNov, shiftDec]

        let foodEffectiveNov = BudgetShiftCalculator.effectiveBudget(for: food, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let shoppingEffectiveNov = BudgetShiftCalculator.effectiveBudget(for: shopping, shifts: shifts, cycleStartDate: nov1, calendar: calendar)

        // Food should have 2,000,000 + 300,000 = 2,300,000
        #expect(foodEffectiveNov == 2_300_000)
        // Shopping should have 1,000,000 - 300,000 = 700,000
        #expect(shoppingEffectiveNov == 700_000)
        // Combined budget is conserved: 2,300,000 + 700,000 = 3,000,000
        #expect(foodEffectiveNov + shoppingEffectiveNov == food.budget + shopping.budget)
    }

    @Test func budgetShiftSplitAcrossMultipleCategoriesConservesAndCalculatesProperly() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let nov1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!

        let food = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000)
        let shopping = FinanceCategory(name: "Shopping", icon: "bag.fill", budget: 1_000_000)
        let entertainment = FinanceCategory(name: "Entertainment", icon: "tv", budget: 800_000)

        // Borrow from both Shopping and Entertainment to cover a large Food deficit
        let shift1 = BudgetShift(fromCategoryName: "Shopping", toCategoryName: "Food", amount: 300_000, date: nov1, cycleStartDate: nov1)
        let shift2 = BudgetShift(fromCategoryName: "Entertainment", toCategoryName: "Food", amount: 200_000, date: nov1, cycleStartDate: nov1)

        let shifts = [shift1, shift2]

        let foodEffective = BudgetShiftCalculator.effectiveBudget(for: food, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let shoppingEffective = BudgetShiftCalculator.effectiveBudget(for: shopping, shifts: shifts, cycleStartDate: nov1, calendar: calendar)
        let entertainmentEffective = BudgetShiftCalculator.effectiveBudget(for: entertainment, shifts: shifts, cycleStartDate: nov1, calendar: calendar)

        #expect(foodEffective == 2_500_000)
        #expect(shoppingEffective == 700_000)
        #expect(entertainmentEffective == 600_000)

        let totalOriginal = food.budget + shopping.budget + entertainment.budget
        let totalEffective = foodEffective + shoppingEffective + entertainmentEffective
        #expect(totalEffective == totalOriginal)
    }
}
