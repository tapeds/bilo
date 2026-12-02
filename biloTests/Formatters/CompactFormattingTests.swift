import Testing
@testable import bilo
import Foundation

struct CompactFormattingTests {
    private func currencySymbol(for code: String) -> String {
        MoneyFormatter.currencySymbol(for: code)
    }

    private func formatCompactNumber(_ value: Int) -> String {
        MoneyFormatter.formatCompactNumber(value)
    }

    private func formatCompactCurrency(_ value: Int, code: String) -> String {
        MoneyFormatter.formatCompactCurrency(value, code: code)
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
        #expect(formatCompactNumber(1_000) == "1K")
        #expect(formatCompactNumber(12_500) == "12.5K")
        #expect(formatCompactNumber(750_000) == "750K")
    }

    @Test func compactNumberFormatsMillionsWithM() {
        #expect(formatCompactNumber(1_000_000) == "1M")
        #expect(formatCompactNumber(2_500_000) == "2.5M")
        #expect(formatCompactNumber(15_000_000) == "15M")
    }

    @Test func compactNumberFormatsBillionsWithB() {
        #expect(formatCompactNumber(1_000_000_000) == "1B")
        #expect(formatCompactNumber(1_200_000_000) == "1.2B")
        #expect(formatCompactNumber(50_000_000_000) == "50B")
    }

    @Test func compactNumberHandlesZeroAndNegativeValues() {
        #expect(formatCompactNumber(0) == "0")
        #expect(formatCompactNumber(-25_000) == "−25K")
        #expect(formatCompactNumber(-3_500_000) == "−3.5M")
    }

    @Test func compactCurrencyIntegratesCurrencySymbolAndCompactNumber() {
        #expect(formatCompactCurrency(750_000, code: "IDR") == "Rp750K")
        #expect(formatCompactCurrency(2_500_000, code: "IDR") == "Rp2.5M")
        #expect(formatCompactCurrency(150, code: "USD") == "$150")
        #expect(formatCompactCurrency(1_200_000, code: "USD") == "$1.2M")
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
