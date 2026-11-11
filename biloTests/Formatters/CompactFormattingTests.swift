import Testing
@testable import bilo
import Foundation

struct CompactFormattingTests {
    private func currencySymbol(for code: String) -> String {
        TodayWidgetFormatter.currencySymbol(for: code)
    }

    private func formatCompactNumber(_ value: Int) -> String {
        TodayWidgetFormatter.formatCompactNumber(value)
    }

    private func formatCompactCurrency(_ value: Int, code: String) -> String {
        TodayWidgetFormatter.formatCompactCurrency(value, code: code)
    }

    @Test func currencySymbolsMapCorrectly() {
        #expect(currencySymbol(for: "IDR") == "Rp")
        #expect(currencySymbol(for: "USD") == "$")
        #expect(currencySymbol(for: "JPY") == "¥")
        #expect(currencySymbol(for: "EUR") == "€")
        #expect(currencySymbol(for: "GBP") == "£")
    }

    @Test func compactNumberFormatsThousandsWithK() {
        #expect(formatCompactNumber(500) == "500")
        #expect(formatCompactNumber(1_000) == "1k")
        #expect(formatCompactNumber(12_500) == "12.5k")
        #expect(formatCompactNumber(750_000) == "750k")
    }

    @Test func compactNumberFormatsMillionsWithM() {
        #expect(formatCompactNumber(1_000_000) == "1m")
        #expect(formatCompactNumber(2_500_000) == "2.5m")
        #expect(formatCompactNumber(15_000_000) == "15m")
    }

    @Test func compactNumberFormatsBillionsWithB() {
        #expect(formatCompactNumber(1_000_000_000) == "1b")
        #expect(formatCompactNumber(1_200_000_000) == "1.2b")
        #expect(formatCompactNumber(50_000_000_000) == "50b")
    }

    @Test func compactNumberHandlesZeroAndNegativeValues() {
        #expect(formatCompactNumber(0) == "0")
        #expect(formatCompactNumber(-25_000) == "−25k")
        #expect(formatCompactNumber(-3_500_000) == "−3.5m")
    }

    @Test func compactCurrencyIntegratesCurrencySymbolAndCompactNumber() {
        #expect(formatCompactCurrency(750_000, code: "IDR") == "Rp 750k")
        #expect(formatCompactCurrency(2_500_000, code: "IDR") == "Rp 2.5m")
        #expect(formatCompactCurrency(150, code: "USD") == "$ 150")
        #expect(formatCompactCurrency(1_200_000, code: "USD") == "$ 1.2m")
    }

    @Test func indonesianCommaFormattingSeparatesDecimalCorrectly() {
        let amount = "1500000.75"
        let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = whole.formatted(.number.locale(Locale(identifier: "id_ID")))
        let formattedAmount = parts.count > 1 ? "\(grouped),\(parts[1])" : grouped

        #expect(formattedAmount.contains(","))
        #expect(formattedAmount.hasSuffix(",75"))
    }
}
