import Foundation

struct ParsedNotificationExpense: Equatable, Sendable {
    let amount: Double
    let type: String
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
        "pemasukan",
        "dana masuk",
        "uang masuk",
        "mutasi masuk",
        "kredit",
        "credited",
        "incoming"
    ]

    private static let explicitExpenseOverrideKeywords: [String] = [
        "spent",
        "paid",
        "pengeluaran",
        "dana keluar",
        "uang keluar",
        "mutasi keluar"
    ]

    private static let expenseKeywords: [String] = [
        "spent",
        "spend",
        "pengeluaran",
        "dana keluar",
        "uang keluar",
        "mutasi keluar",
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

    private static let knownAccounts = [
        "BCA", "Mandiri", "BRI", "BNI", "Jago", "Jenius", "Seabank", "GoPay", "OVO", "DANA", "ShopeePay", "Cash"
    ]

    private static let keywordRegexes: [String: NSRegularExpression] = {
        let allKeywords = Set(rejectionKeywords + incomeKeywords + expenseKeywords + knownAccounts.map { $0.lowercased() })
        var dict: [String: NSRegularExpression] = [:]
        for kw in allKeywords {
            let escaped = NSRegularExpression.escapedPattern(for: kw)
            if let regex = try? NSRegularExpression(pattern: "(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])", options: [.caseInsensitive]) {
                dict[kw] = regex
            }
        }
        return dict
    }()

    private static let prefixAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:rp\.?|idr|usd|sgd|eur|gbp|jpy|\$|€|£|¥)\s*([0-9][0-9.,]*)"#
    )
    private static let suffixAmountRegex = try! NSRegularExpression(
        pattern: #"(?i)\b([0-9][0-9.,]*)\s*(?:idr|usd|sgd|eur|gbp|jpy|rupiah)\b"#
    )
    private static let merchantRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"(?i)\b(?:merchant|outlet|toko)\s*[:\-]\s*([^\n.,;()]+)"#),
        try! NSRegularExpression(pattern: #"(?i)\b(?:at|from|to|where|ke|di|dari)\s+([A-Za-z0-9][A-Za-z0-9 &'\-\._/]{1,48})"#)
    ]
    private static let stopRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"(?i)\s+\b(?:category|kategori)\b.*$"#),
        try! NSRegularExpression(pattern: #"(?i)\s+\b(?:berhasil|sukses|successful|successfully|sebesar|senilai|sejumlah|pada|on|tanggal|tgl|jam|pukul|dengan|via|menggunakan|using|ref|no\.?\s*ref|rp\.?|idr|usd|\$)\b.*$"#),
        try! NSRegularExpression(pattern: #"\s+\d{1,2}[/\-]\d{1,2}(?:[/\-]\d{2,4})?.*$"#),
        try! NSRegularExpression(pattern: #"\s+\d{1,2}:\d{2}.*$"#)
    ]

    private static let categoryStopWords: Set<String> = [
        "and", "or", "the", "of", "in", "to", "for", "dan", "atau", "di", "ke", "dari"
    ]

    static func parse(_ notificationText: String, source: String? = nil, titleOverride: String? = nil) -> ParsedNotificationExpense? {
        let normalized = notificationText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else { return nil }

        let lowercased = normalized.lowercased()

        for keyword in rejectionKeywords {
            if containsKeyword(keyword, in: lowercased) {
                return nil
            }
        }

        let isIncome = incomeKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        let isExpense = expenseKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        guard isIncome || isExpense else { return nil }

        let hasExplicitExpenseOverride = explicitExpenseOverrideKeywords.contains { keyword in
            containsKeyword(keyword, in: lowercased)
        }
        let transactionType = isIncome && !hasExplicitExpenseOverride
            ? "Income"
            : "Expense"

        guard let amount = extractAmount(from: normalized), amount > 0 else {
            return nil
        }

        let finalMerchant: String
        if let override = titleOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            finalMerchant = override
        } else {
            finalMerchant = extractMerchant(from: normalized) ?? ""
        }

        let accountHint = extractAccountHint(from: source) ?? extractAccountHint(from: normalized)

        return ParsedNotificationExpense(
            amount: amount,
            type: transactionType,
            merchantName: finalMerchant,
            detectedAccountHint: accountHint
        )
    }

    static func matchCategory(signals: [String?], availableCategories: [String]) -> String? {
        let categories = availableCategories
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !categories.isEmpty else { return nil }

        for rawSignal in signals {
            guard let signal = rawSignal?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !signal.isEmpty else {
                continue
            }

            if let exact = categories.first(where: { $0.localizedCaseInsensitiveCompare(signal) == .orderedSame }) {
                return exact
            }

            let phraseMatches = categories.filter { containsWholePhrase($0, in: signal) }
            if let bestPhrase = bestLongestMatch(from: phraseMatches) {
                return bestPhrase
            }

            let tokenMatches = categories.filter { category in
                let tokens = significantTokens(for: category)
                return tokens.contains { containsWholePhrase($0, in: signal) }
            }
            if let bestToken = bestLongestMatch(from: tokenMatches) {
                return bestToken
            }
        }

        return nil
    }

    private static func bestLongestMatch(from matches: [String]) -> String? {
        matches.max { lhs, rhs in
            lhs.count < rhs.count
        }
    }

    private static func significantTokens(for category: String) -> [String] {
        let rawTokens = category
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        let qualifying = rawTokens.filter { token in
            token.count >= 3 && !categoryStopWords.contains(token)
        }
        if !qualifying.isEmpty {
            return qualifying
        }
        return rawTokens.filter { !categoryStopWords.contains($0) }
    }

    private static func containsWholePhrase(_ phrase: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: phrase.lowercased())
        let pattern = "(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func containsKeyword(_ keyword: String, in text: String) -> Bool {
        if let regex = keywordRegexes[keyword] {
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            return regex.firstMatch(in: text, range: nsRange) != nil
        }
        let escaped = NSRegularExpression.escapedPattern(for: keyword)
        let pattern = "(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func extractAmount(from text: String) -> Double? {
        if let match = firstRegexCapture(regex: prefixAmountRegex, in: text, group: 1),
           let value = parseNumericAmount(match), value > 0 {
            return value
        }

        if let match = firstRegexCapture(regex: suffixAmountRegex, in: text, group: 1),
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
                cleaned = cleaned.replacingOccurrences(of: ".", with: "")
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            } else {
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
        for regex in merchantRegexes {
            if let rawCandidate = firstRegexCapture(regex: regex, in: text, group: 1),
               let cleaned = cleanMerchantCandidate(rawCandidate), !cleaned.isEmpty {
                return cleaned
            }
        }
        return nil
    }

    private static func cleanMerchantCandidate(_ candidate: String) -> String? {
        var result = candidate.trimmingCharacters(in: .whitespacesAndNewlines)

        for stopRegex in stopRegexes {
            let nsRange = NSRange(result.startIndex..<result.endIndex, in: result)
            if let match = stopRegex.firstMatch(in: result, range: nsRange),
               let range = Range(match.range, in: result) {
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

    private static func extractAccountHint(from text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        let lowercased = text.lowercased()
        return knownAccounts.first { containsKeyword($0.lowercased(), in: lowercased) }
    }

    private static func firstRegexCapture(regex: NSRegularExpression, in text: String, group: Int) -> String? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges > group,
              let range = Range(match.range(at: group), in: text) else {
            return nil
        }
        return String(text[range])
    }
}
