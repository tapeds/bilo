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

struct CSVImportPreview: Equatable {
    let totalRowsParsed: Int
    let validCount: Int
    let failedCount: Int
    let sampleRows: [ImportedTransactionRow]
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

    private static let exportFilenameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let isoStandardFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let fallbackDateFormatters: [DateFormatter] = [
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm",
        "yyyy-MM-dd",
        "dd/MM/yyyy HH:mm",
        "dd/MM/yyyy",
        "MM/dd/yyyy HH:mm",
        "MM/dd/yyyy"
    ].map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    static func defaultExportFilename(asOf date: Date = .now) -> String {
        "bilo-transactions-\(exportFilenameFormatter.string(from: date)).csv"
    }

    static func exportCSV(from context: ModelContext) -> String {
        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)
        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [defaultWs]
        let workspaceById = Dictionary(uniqueKeysWithValues: workspaces.map { ($0.id, $0) })

        let descriptor = FetchDescriptor<FinanceTransaction>(
            sortBy: [SortDescriptor(\.date, order: .forward)]
        )
        let transactions = (try? context.fetch(descriptor)) ?? []

        var rows: [String] = [headers.joined(separator: ",")]
        rows.reserveCapacity(transactions.count + 1)

        for tx in transactions {
            let dateString = isoStandardFormatter.string(from: tx.date)
            let amountString = formatAmount(tx.amount)
            let toAccount = FinanceLedger.targetAccountName(for: tx) ?? ""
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

    static func previewCSV(_ csvText: String, sampleLimit: Int = 3) -> CSVImportPreview {
        let parsed = parseImportRows(csvText)
        return CSVImportPreview(
            totalRowsParsed: parsed.totalRowsParsed,
            validCount: parsed.rows.count,
            failedCount: parsed.failedCount,
            sampleRows: Array(parsed.rows.prefix(max(0, sampleLimit)))
        )
    }

    @MainActor
    @discardableResult
    static func importCSV(_ csvText: String, into context: ModelContext) -> CSVImportSummary {
        let parsed = parseImportRows(csvText)
        guard parsed.totalRowsParsed > 0 else { return CSVImportSummary() }

        let defaultWorkspace = WorkspaceManager.ensureDefaultWorkspace(in: context)
        return FinanceLedger(modelContext: context).importTransactions(
            parsed.rows,
            initialSkippedCount: parsed.failedCount,
            defaultWorkspace: defaultWorkspace
        )
    }

    private static func parseImportRows(_ csvText: String) -> (rows: [ImportedTransactionRow], failedCount: Int, totalRowsParsed: Int) {
        let strippedText = csvText.hasPrefix("\u{FEFF}") ? String(csvText.dropFirst()) : csvText
        let parsedRows = parseCSVRows(strippedText)
        guard !parsedRows.isEmpty else { return ([], 0, 0) }

        let firstRowLower = parsedRows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let hasHeader = firstRowLower.contains("date") && firstRowLower.contains("amount")
        let columnNames = hasHeader ? firstRowLower : headers
        let columnIndexMap = Dictionary(columnNames.enumerated().map { ($1, $0) }, uniquingKeysWith: { _, last in last })
        let startRowIndex = hasHeader ? 1 : 0

        guard startRowIndex < parsedRows.count else { return ([], 0, 0) }

        var parsedImportRows: [ImportedTransactionRow] = []
        var failedCount = 0
        var totalRowsParsed = 0

        for rowIndex in startRowIndex..<parsedRows.count {
            let row = parsedRows[rowIndex]
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                continue
            }
            totalRowsParsed += 1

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
                failedCount += 1
                continue
            }

            let accountName = rawAccount.isEmpty ? "Cash" : rawAccount
            let resolvedTitle: String
            let resolvedCategory: String
            var resolvedToAccount = rawToAccount

            if normalizedType == "Transfer" {
                if resolvedToAccount.isEmpty {
                    resolvedToAccount = FinanceLedger.legacyTargetAccountName(from: rawTitle) ?? ""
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

            let style = fallbackExpenseCategories[resolvedCategory.lowercased()] ?? ("tag.fill", "mint")
            let isRecurring = parseBool(rawRecurring) && normalizedType != "Transfer"

            parsedImportRows.append(
                ImportedTransactionRow(
                    date: date,
                    title: resolvedTitle,
                    amount: amount,
                    type: normalizedType,
                    accountName: accountName,
                    targetAccountName: normalizedType == "Transfer" ? resolvedToAccount : nil,
                    categoryName: resolvedCategory,
                    isRecurring: isRecurring,
                    workspaceName: rawWorkspace,
                    categoryIcon: style.icon,
                    categoryColorName: style.colorName
                )
            )
        }

        return (parsedImportRows, failedCount, totalRowsParsed)
    }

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

        if let date = isoFractionalFormatter.date(from: raw) {
            return date
        }
        if let date = isoStandardFormatter.date(from: raw) {
            return date
        }
        for formatter in fallbackDateFormatters {
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return nil
    }
}
