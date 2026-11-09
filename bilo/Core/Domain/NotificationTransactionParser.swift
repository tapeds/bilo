import Foundation

struct ParsedNotificationExpense: Equatable, Sendable {
    let amount: Double
    let type: String // "Expense" or "Income"
    let merchantName: String
    let detectedAccountHint: String?

    init(
        amount: Double,
        type: String = "Expense",
        merchantName: String = "",
        detectedAccountHint: String? = nil
    ) {
        self.amount = amount
        self.type = type
        self.merchantName = merchantName
        self.detectedAccountHint = detectedAccountHint
    }
}

enum NotificationTransactionParser {
    private static let rejectionKeywords: [String] = [
        "otp",
        "kode verifikasi",
        "verification code",
        "jangan berikan",
        "do not share",
        "one-time password",
        "passcode",
        "kode rahasia",
        "login code",
        "promo",
        "diskon",
        "cashback s/d",
        "cashback hingga",
        "cashback up to",
        "voucher",
        "kupon",
        "special offer",
        "nikmati",
        "aktifkan sekarang"
    ]

    private static let incomeKeywords: [String] = [
        "received",
        "receive",
        "terima",
        "diterima",
        "dana masuk",
        "uang masuk",
        "kredit",
        "credited",
        "incoming"
    ]

    private static let expenseKeywords: [String] = [
        "spent",
        "spend",
        "berhasil",
        "successful",
        "sukses",
        "paid",
        "payment",
        "pembayaran",
        "transaksi",
        "transaction",
        "qris",
        "debit",
        "autodebit",
        "transfer",
        "purchase",
        "pembelian",
        "charged",
        "terkirim",
        "tarik tunai",
        "bayar"
    ]

    static func parse(_ notificationText: String, titleOverride: String? = nil) -> ParsedNotificationExpense? {
        let normalized = notificationText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else { return nil }

        let lowercased = normalized.lowercased()

        // 1. Reject non-transaction notifications (OTP, verification, promos)
        for keyword in rejectionKeywords {
            if containsKeyword(keyword, in: lowercased) {
                return nil
            }
        }

        // 2. Require at least one transaction keyword (either income or expense)
        let isIncome = incomeKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        let isExpense = expenseKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        guard isIncome || isExpense else { return nil }

        let transactionType = isIncome && !containsKeyword("spent", in: lowercased) && !containsKeyword("paid", in: lowercased)
            ? "Income"
            : "Expense"

        // 3. Extract a valid currency amount (> 0)
        guard let amount = extractAmount(from: normalized), amount > 0 else {
            return nil
        }

        // 4. Determine title / merchant from whatever comes after at / from / to / di / ke / dari
        let finalMerchant: String
        if let override = titleOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            finalMerchant = override
        } else {
            finalMerchant = extractMerchant(from: normalized) ?? ""
        }

        let accountHint = extractAccountHint(from: normalized)

        return ParsedNotificationExpense(
            amount: amount,
            type: transactionType,
            merchantName: finalMerchant,
            detectedAccountHint: accountHint
        )
    }

    private static func containsKeyword(_ keyword: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: keyword)
        let pattern = "(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func extractAmount(from text: String) -> Double? {
        // Pattern 1: Currency prefix followed by number (e.g. IDR 33,000.00, Rp 45.000, Rp45.000,00, $12.50, USD 25)
        let prefixPattern = #"(?i)(?:rp\.?|idr|usd|sgd|eur|gbp|jpy|\$|€|£|¥)\s*([0-9][0-9.,]*)"#
        if let match = firstRegexCapture(pattern: prefixPattern, in: text, group: 1),
           let value = parseNumericAmount(match), value > 0 {
            return value
        }

        // Pattern 2: Number followed by currency code (e.g. 45.000 IDR, 25.50 USD)
        let suffixPattern = #"(?i)\b([0-9][0-9.,]*)\s*(?:idr|usd|sgd|eur|gbp|jpy|rupiah)\b"#
        if let match = firstRegexCapture(pattern: suffixPattern, in: text, group: 1),
           let value = parseNumericAmount(match), value > 0 {
            return value
        }

        return nil
    }

    static func parseNumericAmount(_ raw: String) -> Double? {
        var cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .,;-"))
        guard !cleaned.isEmpty else { return nil }

        if cleaned.hasSuffix(",-") {
            cleaned = String(cleaned.dropLast(2))
        }

        let dots = cleaned.filter { $0 == "." }.count
        let commas = cleaned.filter { $0 == "," }.count

        if dots > 0 && commas > 0 {
            let lastDot = cleaned.lastIndex(of: ".")!
            let lastComma = cleaned.lastIndex(of: ",")!
            if lastComma > lastDot {
                // Indonesian/European format: 1.250.000,50
                cleaned = cleaned.replacingOccurrences(of: ".", with: "")
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            } else {
                // US / myBCA format: 33,000.00 or 1,250,000.50
                cleaned = cleaned.replacingOccurrences(of: ",", with: "")
            }
        } else if dots > 1 {
            cleaned = cleaned.replacingOccurrences(of: ".", with: "")
        } else if commas > 1 {
            cleaned = cleaned.replacingOccurrences(of: ",", with: "")
        } else if dots == 1 {
            let parts = cleaned.split(separator: ".")
            if parts.count == 2 && parts[1].count == 3 {
                cleaned = cleaned.replacingOccurrences(of: ".", with: "")
            }
        } else if commas == 1 {
            let parts = cleaned.split(separator: ",")
            if parts.count == 2 && parts[1].count == 3 {
                cleaned = cleaned.replacingOccurrences(of: ",", with: "")
            } else {
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            }
        }

        return Double(cleaned)
    }

    static func extractMerchant(from text: String) -> String? {
        let patterns: [String] = [
            // Explicit "Merchant: X" or "Outlet: X"
            #"(?i)\b(?:merchant|outlet|toko)\s*[:\-]\s*([^\n.,;()]+)"#,
            // Preposition after transaction/amount context: "at X", "from X", "to X", "ke X", "di X", "dari X"
            #"(?i)\b(?:at|from|to|where|ke|di|dari)\s+([A-Za-z0-9][A-Za-z0-9 &'\-\._/]{1,48})"#
        ]

        for pattern in patterns {
            if let rawCandidate = firstRegexCapture(pattern: pattern, in: text, group: 1) {
                if let cleaned = cleanMerchantCandidate(rawCandidate), !cleaned.isEmpty {
                    return cleaned
                }
            }
        }

        return nil
    }

    private static func cleanMerchantCandidate(_ candidate: String) -> String? {
        var result = candidate.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip trailing stop phrases (e.g. "Kopi Kenangan berhasil", "Miscellaneous category", "Starbucks pada 07/11")
        let stopPatterns = [
            #"(?i)\s+\b(?:category|kategori)\b.*$"#,
            #"(?i)\s+\b(?:berhasil|sukses|successful|successfully|sebesar|senilai|sejumlah|pada|on|tanggal|tgl|jam|pukul|dengan|via|menggunakan|using|ref|no\.?\s*ref|rp\.?|idr|usd|\$)\b.*$"#,
            #"\s+\d{1,2}[/\-]\d{1,2}(?:[/\-]\d{2,4})?.*$"#,
            #"\s+\d{1,2}:\d{2}.*$"#
        ]

        for stopPattern in stopPatterns {
            if let range = result.range(of: stopPattern, options: .regularExpression) {
                result = String(result[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        result = result.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:-_()[]\"'"))

        let genericWords: Set<String> = [
            "rekening", "account", "saldo", "balance", "anda", "you", "your",
            "kami", "transaksi", "pembayaran", "qris", "transfer", "berhasil", "sukses"
        ]
        if result.count < 2 || genericWords.contains(result.lowercased()) {
            return nil
        }
        if Double(result.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")) != nil {
            return nil
        }

        return result
    }

    private static func extractAccountHint(from text: String) -> String? {
        let knownAccounts = ["BCA", "Mandiri", "BRI", "BNI", "Jago", "Jenius", "Seabank", "GoPay", "OVO", "DANA", "ShopeePay", "Cash"]
        for acc in knownAccounts {
            if containsKeyword(acc.lowercased(), in: text.lowercased()) {
                return acc
            }
        }
        return nil
    }

    private static func firstRegexCapture(pattern: String, in text: String, group: Int) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges > group,
              let range = Range(match.range(at: group), in: text) else {
            return nil
        }
        return String(text[range])
    }
}
