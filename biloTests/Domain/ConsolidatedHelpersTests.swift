import Testing
@testable import bilo
import Foundation

struct ConsolidatedHelpersTests {
    @Test func roundingAndClampingHelpersWorkConsistently() {
        #expect((12.4).roundedInt == 12)
        #expect((12.5).roundedInt == 13)
        #expect((-12.5).roundedInt == -13)
        #expect(42.clamped(to: 1...31) == 31)
        #expect((-5).clamped(to: 0...100) == 0)
        #expect(15.clamped(to: 1...31) == 15)
    }

    @Test func dailyAllowanceIsConservativeFloorDivision() {
        #expect(FinanceMath.dailyAllowance(budget: 100_000, baselineExpenses: 0, daysRemaining: 3) == 33_333)
        #expect(FinanceMath.dailyAllowance(budget: 100_000, baselineExpenses: 150_000, daysRemaining: 3) == 0)
        #expect(FinanceMath.dailyAllowance(budget: 100_000, baselineExpenses: 0, daysRemaining: 0) == 100_000)
    }

    @Test func moneyFormatterCoversAllSupportedCurrenciesAndParsing() {
        #expect(MoneyFormatter.currencySymbol(for: "SGD") == "S$")
        #expect(MoneyFormatter.currencySymbol(for: "AUD") == "A$")
        #expect(MoneyFormatter.currencySymbol(for: "CAD") == "C$")
        #expect(MoneyFormatter.currencySymbol(for: "CHF") == "CHF")
        #expect(MoneyFormatter.currencySymbol(for: "CNY") == "¥")
        #expect(MoneyFormatter.currencySymbol(for: "KRW") == "₩")
        #expect(MoneyFormatter.currencySymbol(for: "MYR") == "RM")
        #expect(MoneyFormatter.currencySymbol(for: "THB") == "฿")

        #expect(MoneyFormatter.formatEditableAmount(50_000.0) == "50000")
        #expect(MoneyFormatter.formatEditableAmount(12.5) == "12.50")
        #expect(MoneyFormatter.parseDouble("1,250.50") == 1250.5)
        #expect(MoneyFormatter.parseInt("Rp 250.000") == 250000)
        #expect(MoneyFormatter.formatAmountInput("1500000.75", code: "IDR").hasSuffix(",75"))
    }

    @Test func safeToSpendStatusSemantics() {
        #expect(SafeToSpendStatus.evaluate(totalBudget: 0, safePerDay: 0, spentToday: 0) == .noBudget)
        #expect(SafeToSpendStatus.evaluate(totalBudget: 1_000_000, safePerDay: 0, spentToday: 0) == .exhausted)
        #expect(SafeToSpendStatus.evaluate(totalBudget: 1_000_000, safePerDay: 50_000, spentToday: 75_000) == .overToday(overAmount: 25_000))
        #expect(SafeToSpendStatus.evaluate(totalBudget: 1_000_000, safePerDay: 50_000, spentToday: 50_000) == .atLimit)
        #expect(SafeToSpendStatus.evaluate(totalBudget: 1_000_000, safePerDay: 50_000, spentToday: 20_000) == .onTrack(leftToday: 30_000))
    }

    @Test func cycleProgressExposesInclusiveAndAfterTodayDayCounts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let rule = CycleRule(startDay: 1)
        let lastDay = calendar.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 12))!
        let progress = FinanceMonthCycle.cycleProgress(asOf: lastDay, rule: rule, calendar: calendar)

        #expect(progress.length == 31)
        #expect(progress.elapsedDays == 31)
        #expect(progress.daysRemainingInclusive == 1)
        #expect(progress.daysAfterToday == 0)
    }

    @Test func billNextDueDateAdvancesCaseInsensitively() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let base = calendar.date(from: DateComponents(year: 2026, month: 3, day: 1))!

        let weekly = FinanceBill(title: "Gym", amount: 100_000, dueDate: base, frequency: "weekly")
        let nextWeek = weekly.nextDueDate(calendar: calendar)!
        #expect(calendar.dateComponents([.day], from: base, to: nextWeek).day == 7)

        let yearly = FinanceBill(title: "Domain", amount: 200_000, dueDate: base, frequency: "Yearly")
        let nextYear = yearly.nextDueDate(calendar: calendar)!
        #expect(calendar.component(.year, from: nextYear) == 2027)
    }

    @Test func numericKeypadAuxiliaryKeyAdaptsByCurrency() {
        for code in ["IDR", "idr", "JPY", "KRW"] {
            #expect(NumericKeypadAuxiliaryKey.forCurrency(code, allowsDecimal: true) == .tripleZero)
            #expect(NumericKeypadAuxiliaryKey.forCurrency(code, allowsDecimal: false) == .tripleZero)
        }
        for code in ["USD", "EUR", "SGD"] {
            #expect(NumericKeypadAuxiliaryKey.forCurrency(code, allowsDecimal: true) == .decimal)
            #expect(NumericKeypadAuxiliaryKey.forCurrency(code, allowsDecimal: false) == .none)
        }
    }

    @Test func numericKeypadTripleZeroAndBackspaceBehavior() {
        #expect(NumericKeypad.applyKey("000", to: "0", allowsDecimal: false, maxDigits: 12) == "0")
        #expect(NumericKeypad.applyKey("000", to: "25", allowsDecimal: false, maxDigits: 12) == "25000")
        #expect(NumericKeypad.applyKey("000", to: "25000", allowsDecimal: false, maxDigits: 12) == "25000000")
        #expect(NumericKeypad.applyKey("000", to: "123456789", allowsDecimal: false, maxDigits: 12) == "123456789000")
        #expect(NumericKeypad.applyKey("000", to: "1234567890", allowsDecimal: false, maxDigits: 12) == "1234567890")
        #expect(NumericKeypad.applyKey("000", to: "12.5", allowsDecimal: true, maxDigits: 12) == "12.5")
        #expect(NumericKeypad.applyKey("delete.left", to: "25000", allowsDecimal: false, maxDigits: 12) == "2500")
        #expect(NumericKeypad.applyKey("delete.left", to: "5", allowsDecimal: false, maxDigits: 12) == "0")
        #expect(NumericKeypad.applyKey("delete.left", to: "", allowsDecimal: false, maxDigits: 12) == "0")
    }
}
