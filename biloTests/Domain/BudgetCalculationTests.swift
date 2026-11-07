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
    }

    @Test func budgetPaceStatusTransitionsBetweenSafeWarningAndCritical() {
        let budgetLimit = 3_000_000
        let expectedSpend = 1_000_000 // Day 10 of 30

        // 1. Safe (spent <= expectedSpend) -> Green
        let safeStatus = BudgetCycleCard.PaceStatus.status(
            spent: 800_000,
            expectedSpend: expectedSpend,
            budgetLimit: budgetLimit
        )
        #expect(safeStatus == .safe)
        #expect(safeStatus.color == Palette.green)
        #expect(safeStatus.title == "On track")

        let exactlyOnPace = BudgetCycleCard.PaceStatus.status(
            spent: 1_000_000,
            expectedSpend: expectedSpend,
            budgetLimit: budgetLimit
        )
        #expect(exactlyOnPace == .safe)
        #expect(exactlyOnPace.color == Palette.green)

        // 2. Warning / Not good pace (spent > expectedSpend, but within 20% tolerance) -> Yellow
        let warningStatus = BudgetCycleCard.PaceStatus.status(
            spent: 1_100_000, // 10% over expected, 100k over pace (tolerance = max(200k, 150k) = 200k)
            expectedSpend: expectedSpend,
            budgetLimit: budgetLimit
        )
        #expect(warningStatus == .warning)
        #expect(warningStatus.color == Palette.yellow)
        #expect(warningStatus.title == "Pacing fast")

        // 3. Critical / Over pace much (over tolerance or over total budget) -> Red (coral)
        let criticalPaceStatus = BudgetCycleCard.PaceStatus.status(
            spent: 1_350_000, // 350k over expected (exceeds 200k tolerance)
            expectedSpend: expectedSpend,
            budgetLimit: budgetLimit
        )
        #expect(criticalPaceStatus == .critical)
        #expect(criticalPaceStatus.color == Palette.coral)
        #expect(criticalPaceStatus.title == "Running hot")

        // 4. Over total budget limit -> Critical (Red)
        let overBudgetStatus = BudgetCycleCard.PaceStatus.status(
            spent: 3_200_000,
            expectedSpend: expectedSpend,
            budgetLimit: budgetLimit
        )
        #expect(overBudgetStatus == .critical)
        #expect(overBudgetStatus.color == Palette.coral)

        // 5. No budget limit set (0) -> Safe
        let noBudgetStatus = BudgetCycleCard.PaceStatus.status(
            spent: 500_000,
            expectedSpend: 0,
            budgetLimit: 0
        )
        #expect(noBudgetStatus == .safe)
    }
}
