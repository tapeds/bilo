import Foundation

public enum MoneyFormatter {
    public static func currencySymbol(for code: String) -> String {
        switch code.uppercased() {
        case "IDR": return "Rp"
        case "USD": return "$"
        case "EUR": return "€"
        case "JPY", "CNY": return "¥"
        case "GBP": return "£"
        case "SGD": return "S$"
        case "AUD": return "A$"
        case "CAD": return "C$"
        case "CHF": return "CHF"
        case "KRW": return "₩"
        case "MYR": return "RM"
        case "THB": return "฿"
        default: return "$"
        }
    }

    public static func locale(for code: String) -> Locale {
        code.uppercased() == "IDR" ? Locale(identifier: "id_ID") : .current
    }

    public static func formatCurrency(_ amount: Int, code: String) -> String {
        amount.formatted(.currency(code: code).locale(locale(for: code)).precision(.fractionLength(0)))
    }

    public static func formatCurrency(_ amount: Double, code: String) -> String {
        formatCurrency(amount.roundedInt, code: code)
    }

    public static func formatCompactNumber(_ value: Int) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "−" : ""
        if absVal >= 1_000_000_000 {
            let formatted = String(format: absVal < 10_000_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)b"
        } else if absVal >= 1_000_000 {
            let formatted = String(format: absVal < 10_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)m"
        } else if absVal >= 1_000 {
            let formatted = String(format: absVal < 100_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)k"
        } else {
            return "\(sign)\(absVal)"
        }
    }

    public static func formatCompactCurrency(_ value: Int, code: String) -> String {
        let sign = value < 0 ? "−" : ""
        let symbol = currencySymbol(for: code)
        let absFormatted = formatCompactNumber(abs(value))
        return "\(sign)\(symbol) \(absFormatted)"
    }

    public static func formatCompactCurrency(_ value: Double, code: String) -> String {
        formatCompactCurrency(value.roundedInt, code: code)
    }

    /// Formats a whole number with grouping separators appropriate for `code` (without currency symbol).
    public static func formatPlainNumber(_ value: Int, code: String) -> String {
        value.formatted(.number.locale(locale(for: code)))
    }

    /// Formats a numeric keypad string (e.g. `"1500000"` or `"1500000.75"`) with locale-appropriate grouping & decimal separator.
    public static func formatAmountInput(_ rawText: String, code: String) -> String {
        let loc = locale(for: code)
        let parts = rawText.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = whole.formatted(.number.locale(loc))
        if parts.count > 1 {
            let decimalSep = loc.decimalSeparator ?? "."
            return "\(grouped)\(decimalSep)\(parts[1])"
        }
        return grouped
    }

    /// Formats a `Double` into a clean editable string (integer if whole, else 2 decimal places).
    public static func formatEditableAmount(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(value.roundedInt)
        }
        return String(format: "%.2f", value)
    }

    public static func parseDouble(_ text: String) -> Double {
        let cleaned = text.replacingOccurrences(of: ",", with: "")
            .filter { $0.isNumber || $0 == "." }
        return Double(cleaned) ?? 0
    }

    public static func parseInt(_ text: String) -> Int {
        Int(text.filter(\.isNumber)) ?? 0
    }

    public static func formatPercent(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(value.roundedInt)
        }
        return String(format: "%.1f", value)
    }
}

public typealias TodayWidgetFormatter = MoneyFormatter
