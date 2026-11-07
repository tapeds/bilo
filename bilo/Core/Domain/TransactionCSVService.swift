import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct CSVTransactionDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }

    var csvText: String

    init(csvText: String = "") {
        self.csvText = csvText
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let text = String(data: data, encoding: .utf8) {
            self.csvText = text
        } else {
            self.csvText = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = Data(csvText.utf8)
        return FileWrapper(regularFileWithContents: data)
    }
}

struct CSVImportSummary: Equatable {
    var importedCount: Int = 0
    var skippedCount: Int = 0
    var createdWorkspacesCount: Int = 0
    var createdAccountsCount: Int = 0
    var createdCategoriesCount: Int = 0
}

enum TransactionCSVService {
    static let headers = [
        "date",
        "title",
        "amount",
        "type",
        "account",
        "to_account",
        "category",
        "is_recurring",
        "workspace"
    ]

    private static let fallbackExpenseCategories: [String: (icon: String, colorName: String)] = [
        "food & dining": ("fork.knife", "coral"),
        "transport": ("car.fill", "teal"),
        "shopping": ("bag.fill", "mint"),
        "bills & utilities": ("bolt.fill", "lime"),
        "subscriptions": ("arrow.triangle.2.circlepath", "violet"),
        "rent": ("house.fill", "blue"),
        "others": ("ellipsis", "grey")
    ]

    static func defaultExportFilename(asOf date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "bilo-transactions-\(formatter.string(from: date)).csv"
    }

    // MARK: - Export

    static func exportCSV(from context: ModelContext) -> String {
        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)
        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [defaultWs]
        let workspaceById = Dictionary(uniqueKeysWithValues: workspaces.map { ($0.id, $0) })

        let descriptor = FetchDescriptor<FinanceTransaction>(
            sortBy: [SortDescriptor(\.date, order: .forward)]
        )
        let transactions = (try? context.fetch(descriptor)) ?? []

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]

        var rows: [String] = [headers.joined(separator: ",")]
        rows.reserveCapacity(transactions.count + 1)

        for tx in transactions {
            let dateString = isoFormatter.string(from: tx.date)
            let amountString = formatAmount(tx.amount)
            let toAccount = FinanceSyncCoordinator.targetAccountName(for: tx) ?? ""
            let workspaceName: String
            if let wid = tx.workspaceId, let ws = workspaceById[wid] {
                workspaceName = ws.name
            } else {
                workspaceName = defaultWs.name
            }

            let fields = [
                dateString,
                tx.title,
                amountString,
                tx.type,
                tx.accountName,
                toAccount,
                tx.categoryName,
                tx.isRecurring ? "true" : "false",
                workspaceName
            ]

            rows.append(fields.map(escapeCSVField).joined(separator: ","))
        }

        return rows.joined(separator: "\n")
    }

    // MARK: - Import

    @discardableResult
    static func importCSV(_ csvText: String, into context: ModelContext) -> CSVImportSummary {
        var summary = CSVImportSummary()

        let strippedText = csvText.hasPrefix("\u{FEFF}") ? String(csvText.dropFirst()) : csvText
        let parsedRows = parseCSVRows(strippedText)
        guard !parsedRows.isEmpty else { return summary }

        let defaultWorkspace = WorkspaceManager.ensureDefaultWorkspace(in: context)
        var workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [defaultWorkspace]
        var accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        var categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        var existingTransactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []

        // Determine if first row is a header row
        let firstRowLower = parsedRows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let hasHeader = firstRowLower.contains("date") && firstRowLower.contains("amount")
        let columnIndexMap: [String: Int]
        let startRowIndex: Int

        if hasHeader {
            var map: [String: Int] = [:]
            for (index, colName) in firstRowLower.enumerated() {
                map[colName] = index
            }
            columnIndexMap = map
            startRowIndex = 1
        } else {
            var map: [String: Int] = [:]
            for (index, colName) in headers.enumerated() {
                map[colName] = index
            }
            columnIndexMap = map
            startRowIndex = 0
        }

        guard startRowIndex < parsedRows.count else { return summary }

        for rowIndex in startRowIndex..<parsedRows.count {
            let row = parsedRows[rowIndex]
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                continue
            }

            func value(for column: String) -> String {
                guard let idx = columnIndexMap[column], idx < row.count else { return "" }
                return row[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let rawDate = value(for: "date")
            let rawTitle = value(for: "title")
            let rawAmount = value(for: "amount")
            let rawType = value(for: "type")
            let rawAccount = value(for: "account")
            let rawToAccount = value(for: "to_account")
            let rawCategory = value(for: "category")
            let rawRecurring = value(for: "is_recurring")
            let rawWorkspace = value(for: "workspace")

            guard let date = parseDate(rawDate),
                  let amount = parseAmount(rawAmount),
                  amount > 0,
                  let normalizedType = normalizeType(rawType) else {
                summary.skippedCount += 1
                continue
            }

            // 1. Resolve or create workspace
            let targetWorkspace: FinanceWorkspace
            if rawWorkspace.isEmpty || rawWorkspace.caseInsensitiveCompare(defaultWorkspace.name) == .orderedSame {
                targetWorkspace = defaultWorkspace
            } else if let existingWs = workspaces.first(where: { $0.name.caseInsensitiveCompare(rawWorkspace) == .orderedSame }) {
                targetWorkspace = existingWs
            } else {
                let newWs = FinanceWorkspace(
                    name: rawWorkspace,
                    currencyCode: defaultWorkspace.currencyCode
                )
                context.insert(newWs)
                workspaces.append(newWs)
                targetWorkspace = newWs
                summary.createdWorkspacesCount += 1
            }

            // 2. Normalize account, target account, category, and title
            let accountName = rawAccount.isEmpty ? "Cash" : rawAccount
            let resolvedTitle: String
            let resolvedCategory: String
            var resolvedToAccount = rawToAccount

            if normalizedType == "Transfer" {
                if resolvedToAccount.isEmpty {
                    let parts = rawTitle.components(separatedBy: " ➔ ")
                    if parts.count > 1 {
                        resolvedToAccount = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                let destination = resolvedToAccount.isEmpty ? "Account" : resolvedToAccount
                if rawTitle.contains(" ➔ ") {
                    resolvedTitle = rawTitle
                } else {
                    resolvedTitle = "Transfer: \(accountName) ➔ \(destination)"
                }
                resolvedCategory = "Transfer"
            } else if normalizedType == "Income" {
                resolvedCategory = rawCategory.isEmpty ? "Salary" : rawCategory
                resolvedTitle = rawTitle.isEmpty ? resolvedCategory : rawTitle
            } else {
                resolvedCategory = rawCategory.isEmpty ? "Others" : rawCategory
                resolvedTitle = rawTitle.isEmpty ? resolvedCategory : rawTitle
            }

            // 3. Check for duplicates within the resolved workspace
            let isDuplicate = existingTransactions.contains { existing in
                let sameWorkspace = targetWorkspace.matches(workspaceId: existing.workspaceId)
                let sameTitle = existing.title == resolvedTitle
                let sameType = existing.type == normalizedType
                let sameAccount = existing.accountName == accountName
                let sameAmount = abs(existing.amount - amount) < 0.001
                let sameDate = abs(existing.date.timeIntervalSince(date)) < 1.0
                return sameWorkspace && sameTitle && sameType && sameAccount && sameAmount && sameDate
            }

            if isDuplicate {
                summary.skippedCount += 1
                continue
            }

            // 4. Auto-create missing accounts in targetWorkspace
            if !accountName.isEmpty {
                let accountExists = accounts.contains { acc in
                    targetWorkspace.matches(workspaceId: acc.workspaceId) && acc.name == accountName
                }
                if !accountExists {
                    let newAccount = FinanceAccount(
                        name: accountName,
                        kind: accountName.caseInsensitiveCompare("Cash") == .orderedSame ? "Cash" : "Bank",
                        balance: 0,
                        colorName: "mint",
                        workspaceId: targetWorkspace.id
                    )
                    context.insert(newAccount)
                    accounts.append(newAccount)
                    summary.createdAccountsCount += 1
                }
            }

            if normalizedType == "Transfer", !resolvedToAccount.isEmpty {
                let targetAccountExists = accounts.contains { acc in
                    targetWorkspace.matches(workspaceId: acc.workspaceId) && acc.name == resolvedToAccount
                }
                if !targetAccountExists {
                    let newTargetAccount = FinanceAccount(
                        name: resolvedToAccount,
                        kind: resolvedToAccount.caseInsensitiveCompare("Cash") == .orderedSame ? "Cash" : "Bank",
                        balance: 0,
                        colorName: "mint",
                        workspaceId: targetWorkspace.id
                    )
                    context.insert(newTargetAccount)
                    accounts.append(newTargetAccount)
                    summary.createdAccountsCount += 1
                }
            }

            // 5. Auto-create missing expense category in targetWorkspace
            if normalizedType == "Expense", !resolvedCategory.isEmpty {
                let categoryExists = categories.contains { cat in
                    targetWorkspace.matches(workspaceId: cat.workspaceId) && cat.name == resolvedCategory
                }
                if !categoryExists {
                    let style = fallbackExpenseCategories[resolvedCategory.lowercased()] ?? ("tag.fill", "mint")
                    let newCategory = FinanceCategory(
                        name: resolvedCategory,
                        icon: style.icon,
                        budget: 0,
                        colorName: style.colorName,
                        workspaceId: targetWorkspace.id
                    )
                    context.insert(newCategory)
                    categories.append(newCategory)
                    summary.createdCategoriesCount += 1
                }
            }

            // 6. Insert transaction and apply balance change
            let isRecurring = parseBool(rawRecurring) && normalizedType != "Transfer"

            let newTx = FinanceTransaction(
                title: resolvedTitle,
                amount: amount,
                type: normalizedType,
                accountName: accountName,
                categoryName: resolvedCategory,
                date: date,
                isRecurring: isRecurring,
                workspaceId: targetWorkspace.id
            )
            context.insert(newTx)
            existingTransactions.append(newTx)

            FinanceSyncCoordinator.applyBalanceChange(for: newTx, in: context)
            summary.importedCount += 1
        }

        if summary.importedCount > 0 || summary.createdWorkspacesCount > 0 || summary.createdAccountsCount > 0 || summary.createdCategoriesCount > 0 {
            FinanceSyncCoordinator.saveAndSync(context)
        }

        return summary
    }

    // MARK: - Helpers

    static func escapeCSVField(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return field
    }

    static func parseCSVRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        var iterator = text.makeIterator()
        var lookahead: Character? = iterator.next()

        while let char = lookahead {
            lookahead = iterator.next()

            if inQuotes {
                if char == "\"" {
                    if lookahead == "\"" {
                        currentField.append("\"")
                        lookahead = iterator.next()
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(char)
                }
            } else {
                if char == "\"" {
                    inQuotes = true
                } else if char == "," {
                    currentRow.append(currentField)
                    currentField = ""
                } else if char == "\r" {
                    if lookahead == "\n" {
                        lookahead = iterator.next()
                    }
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else if char == "\n" {
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(char)
                }
            }
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }

        return rows
    }

    private static func formatAmount(_ amount: Double) -> String {
        if amount.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", amount)
        }
        return String(amount)
    }

    private static func parseAmount(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
        return Double(cleaned)
    }

    private static func normalizeType(_ raw: String) -> String? {
        switch raw.lowercased() {
        case "expense": return "Expense"
        case "income": return "Income"
        case "transfer": return "Transfer"
        default: return nil
        }
    }

    private static func parseBool(_ raw: String) -> Bool {
        switch raw.lowercased() {
        case "true", "1", "yes", "y":
            return true
        default:
            return false
        }
    }

    private static func parseDate(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }

        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoWithFractional.date(from: raw) {
            return date
        }

        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]
        if let date = isoStandard.date(from: raw) {
            return date
        }

        let fallbackFormats = [
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "dd/MM/yyyy HH:mm",
            "dd/MM/yyyy",
            "MM/dd/yyyy HH:mm",
            "MM/dd/yyyy"
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in fallbackFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) {
                return date
            }
        }

        return nil
    }
}
