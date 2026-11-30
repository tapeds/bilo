import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct CreditAccountTests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = FinanceSchema.schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func dueDateSameMonthVsNextMonthAndClamping() {
        let cal = calendar

        let cutoffNov = CreditAccountCalculator.clampedDate(year: 2026, month: 11, day: 15, calendar: cal)
        let dueDec = CreditAccountCalculator.dueDate(forCutoff: cutoffNov, statementDay: 15, dueDay: 1, calendar: cal)
        #expect(cal.isDate(dueDec, inSameDayAs: date(2026, 12, 1)))

        let cutoffNov5 = CreditAccountCalculator.clampedDate(year: 2026, month: 11, day: 5, calendar: cal)
        let dueNov25 = CreditAccountCalculator.dueDate(forCutoff: cutoffNov5, statementDay: 5, dueDay: 25, calendar: cal)
        #expect(cal.isDate(dueNov25, inSameDayAs: date(2026, 11, 25)))

        let febClamped = CreditAccountCalculator.clampedDate(year: 2026, month: 2, day: 31, calendar: cal)
        #expect(cal.isDate(febClamped, inSameDayAs: date(2026, 2, 28)))
    }

    @Test func revolvingStatementSeparatesBilledDueAndUnbilled() {
        let cal = calendar
        let cc = FinanceAccount(
            name: "BCA CC",
            kind: "Credit",
            balance: -1_500_000,
            creditLimit: 10_000_000,
            statementDay: 15,
            dueDay: 1
        )
        let txBilled = FinanceTransaction(
            title: "Dinner",
            amount: 1_000_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Food & dining",
            date: date(2026, 11, 10),
            isCreditCharge: true
        )
        let txUnbilled = FinanceTransaction(
            title: "Shoes",
            amount: 500_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Shopping",
            date: date(2026, 11, 20),
            isCreditCharge: true
        )

        let summary = CreditAccountCalculator.summarize(
            account: cc,
            transactions: [txBilled, txUnbilled],
            referenceDate: date(2026, 11, 25),
            calendar: cal
        )

        #expect(summary.totalOwed == 1_500_000)
        #expect(summary.billedUnpaidAmount == 1_000_000)
        #expect(summary.dueAmount == 1_000_000)
        #expect(summary.unbilledAmount == 500_000)
        #expect(summary.isStatementClosed == true)
        #expect(summary.isOverdue == false)
        #expect(cal.isDate(summary.nextDueDate, inSameDayAs: date(2026, 12, 1)))
        #expect(cc.availableCredit == 8_500_000)
    }

    @Test func overdueDetectedWhenDueDatePassesUnpaid() {
        let cal = calendar
        let cc = FinanceAccount(
            name: "SPayLater",
            kind: "Credit",
            balance: -800_000,
            statementDay: 15,
            dueDay: 1
        )
        let tx = FinanceTransaction(
            title: "Groceries",
            amount: 800_000,
            type: "Expense",
            accountName: "SPayLater",
            categoryName: "Food & dining",
            date: date(2026, 11, 5),
            isCreditCharge: true
        )

        let summary = CreditAccountCalculator.summarize(
            account: cc,
            transactions: [tx],
            referenceDate: date(2026, 12, 3),
            calendar: cal
        )

        #expect(summary.isOverdue == true)
        #expect(summary.dueAmount == 800_000)
        #expect(cal.isDate(summary.nextDueDate, inSameDayAs: date(2026, 12, 1)))
    }

    @Test func installmentSplitsAcrossCyclesWithFee() {
        let cal = calendar
        let paylater = FinanceAccount(
            name: "SPayLater",
            kind: "Credit",
            balance: -3_150_000,
            statementDay: 15,
            dueDay: 1
        )
        let installmentTx = FinanceTransaction(
            title: "Headphones",
            amount: 3_150_000,
            type: "Expense",
            accountName: "SPayLater",
            categoryName: "Shopping",
            date: date(2026, 11, 10),
            isCreditCharge: true,
            installmentMonths: 3,
            installmentMonthlyAmount: 1_050_000,
            installmentFee: 150_000
        )

        let summary = CreditAccountCalculator.summarize(
            account: paylater,
            transactions: [installmentTx],
            referenceDate: date(2026, 11, 25),
            calendar: cal
        )

        #expect(summary.totalOwed == 3_150_000)
        #expect(summary.dueAmount == 1_050_000)
        #expect(summary.unbilledAmount == 1_050_000)
        #expect(summary.futureInstallmentsAmount == 1_050_000)
        #expect(summary.activeInstallments.count == 1)
        #expect(summary.activeInstallments.first?.billedMonths == 1)
        #expect(summary.activeInstallments.first?.remainingMonths == 2)
    }

    @Test func cashBasisExcludesCreditSwipesAndAttributesPayoffToOriginalCategories() {
        let cal = calendar
        let cc = FinanceAccount(
            name: "BCA CC",
            kind: "Credit",
            balance: -2_000_000,
            statementDay: 15,
            dueDay: 1
        )
        let foodSwipe = FinanceTransaction(
            title: "Lunch",
            amount: 1_500_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Food & dining",
            date: date(2026, 11, 8),
            isCreditCharge: true
        )
        let shopSwipe = FinanceTransaction(
            title: "Jacket",
            amount: 500_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Shopping",
            date: date(2026, 11, 12),
            isCreditCharge: true
        )

        let beforeSummary = CycleSpendingSummary.compute(
            transactions: [foodSwipe, shopSwipe],
            cycleStart: date(2026, 11, 1),
            cycleEnd: date(2026, 12, 1)
        )
        #expect(beforeSummary.totalExpenses == 0)
        #expect(beforeSummary.spentByCategory.isEmpty)

        let breakdown = CreditAccountCalculator.categoryBreakdownForPayment(
            paymentAmount: 1_000_000,
            account: cc,
            transactions: [foodSwipe, shopSwipe],
            referenceDate: date(2026, 11, 28),
            calendar: cal
        )
        #expect(breakdown["Food & dining"]?.roundedInt == 750_000)
        #expect(breakdown["Shopping"]?.roundedInt == 250_000)

        let paymentTx = FinanceTransaction(
            title: "Paid BCA CC",
            amount: 1_000_000,
            type: "CreditPayment",
            accountName: "BCA",
            categoryName: "Food & dining",
            date: date(2026, 11, 28),
            creditPaymentAccountName: "BCA CC",
            creditCategoryBreakdownJSON: FinanceTransaction.encodeCreditCategoryBreakdown(breakdown)
        )

        let afterSummary = CycleSpendingSummary.compute(
            transactions: [foodSwipe, shopSwipe, paymentTx],
            cycleStart: date(2026, 11, 1),
            cycleEnd: date(2026, 12, 1)
        )
        #expect(afterSummary.totalExpenses == 1_000_000)
        #expect(afterSummary.spentByCategory["Food & dining"] == 750_000)
        #expect(afterSummary.spentByCategory["Shopping"] == 250_000)
    }

    @Test func creditPaymentUpdatesLiquidAndCreditBalancesAndIsNetWorthNeutral() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let bank = FinanceAccount(name: "BCA", kind: "Bank", balance: 5_000_000)
        let cc = FinanceAccount(name: "BCA CC", kind: "Credit", balance: 0, statementDay: 15, dueDay: 1)
        context.insert(bank)
        context.insert(cc)

        let swipe = FinanceTransaction(
            title: "Dinner",
            amount: 400_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Food & dining",
            date: date(2026, 11, 10),
            isCreditCharge: true
        )
        context.insert(swipe)
        FinanceLedger.applyBalanceChange(for: swipe, accounts: [bank, cc], in: context)

        #expect(cc.balance == -400_000)
        #expect(cc.owedAmount == 400_000)
        #expect(bank.balance + cc.balance == 4_600_000)

        let payment = FinanceTransaction(
            title: "Paid BCA CC",
            amount: 400_000,
            type: "CreditPayment",
            accountName: "BCA",
            categoryName: "Food & dining",
            date: date(2026, 11, 28),
            creditPaymentAccountName: "BCA CC"
        )
        context.insert(payment)
        FinanceLedger.applyBalanceChange(for: payment, accounts: [bank, cc], in: context)

        #expect(bank.balance == 4_600_000)
        #expect(cc.balance == 0)
        #expect(cc.owedAmount == 0)
        #expect(bank.balance + cc.balance == 4_600_000)

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: 4_600_000,
            cycleStart: date(2026, 11, 1),
            transactions: [swipe, payment],
            asOf: date(2026, 11, 28),
            calendar: calendar
        )
        #expect(history.first == 5_000_000)
        #expect(history.last == 4_600_000)
    }

    @Test func upcomingObligationsIncludesDueWithinWindowAndOverdue() {
        let cal = calendar
        let cc = FinanceAccount(
            name: "BCA CC",
            kind: "Credit",
            balance: -1_200_000,
            statementDay: 15,
            dueDay: 1
        )
        let tx = FinanceTransaction(
            title: "Flight",
            amount: 1_200_000,
            type: "Expense",
            accountName: "BCA CC",
            categoryName: "Transport",
            date: date(2026, 11, 10),
            isCreditCharge: true
        )

        let upcoming = CreditAccountCalculator.upcomingObligations(
            accounts: [cc],
            transactions: [tx],
            days: 7,
            relativeTo: date(2026, 11, 26),
            calendar: cal
        )
        #expect(upcoming.count == 1)
        #expect(upcoming.first?.amount == 1_200_000)

        let notYet = CreditAccountCalculator.upcomingObligations(
            accounts: [cc],
            transactions: [tx],
            days: 7,
            relativeTo: date(2026, 11, 20),
            calendar: cal
        )
        #expect(notYet.isEmpty)
    }

    @Test func initialBalanceAfterCutoffFallsIntoNextCycleDueDate() {
        let cal = calendar
        let paylater = FinanceAccount(
            name: "SPayLater",
            kind: "Credit",
            balance: -1_000_000,
            statementDay: 25,
            dueDay: 1
        )
        let initialTx = FinanceTransaction(
            title: "Initial balance",
            amount: 1_000_000,
            type: "Expense",
            accountName: "SPayLater",
            categoryName: "",
            date: date(2026, 11, 29)
        )

        let summary = CreditAccountCalculator.summarize(
            account: paylater,
            transactions: [initialTx],
            referenceDate: date(2026, 11, 29),
            calendar: cal
        )

        #expect(summary.dueAmount == 1_000_000)
        #expect(summary.isOverdue == false)
        #expect(cal.isDate(summary.nextDueDate, inSameDayAs: date(2027, 1, 1)))
    }
}
