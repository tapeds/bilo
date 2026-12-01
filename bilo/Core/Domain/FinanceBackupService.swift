import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct FinanceBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum BackupImportMode: String, CaseIterable, Equatable {
    case replace = "Replace all"
    case merge = "Merge"
}

enum FinanceBackupError: LocalizedError {
    case unsupportedVersion(Int)
    case emptyBackup

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "Backup format v\(version) is not supported by this version of bilo."
        case .emptyBackup:
            return "This backup file contains no data to restore."
        }
    }
}

struct BackupPreferences: Codable, Equatable {
    let cycleStartDay: Int
    let currencyCode: String
}

struct BackupWorkspace: Codable, Equatable {
    let id: UUID
    let name: String
    let icon: String
    let colorName: String
    let currencyCode: String
    let isDefault: Bool
    let createdAt: Date
    let cycleStartDay: Int?
    let cycleWeekendRuleRaw: String?
    let cycleOverrides: [String: String]
}

struct BackupAccount: Codable, Equatable {
    let entityId: UUID
    let name: String
    let kind: String
    let balance: Int
    let colorName: String?
    let workspaceId: UUID?
    let creditLimit: Int?
    let statementDay: Int?
    let dueDay: Int?
}

struct BackupCategory: Codable, Equatable {
    let entityId: UUID
    let name: String
    let icon: String
    let budget: Int
    let colorName: String?
    let workspaceId: UUID?
    let trackInSafeToSpend: Bool
}

struct BackupBill: Codable, Equatable {
    let entityId: UUID
    let title: String
    let amount: Int
    let dueDate: Date
    let frequency: String
    let categoryName: String
    let accountName: String
    let createdAt: Date
    let workspaceId: UUID?
    let accountId: UUID?
    let categoryId: UUID?
}

struct BackupTransaction: Codable, Equatable {
    let title: String
    let amount: Double
    let type: String
    let accountName: String
    let categoryName: String
    let date: Date
    let isRecurring: Bool
    let workspaceId: UUID?
    let splitId: UUID?
    let personalAmount: Double?
    let isCreditCharge: Bool
    let installmentMonths: Int?
    let installmentMonthlyAmount: Double?
    let installmentFee: Double?
    let creditPaymentAccountName: String?
    let creditCategoryBreakdownJSON: String?
    let billId: UUID?
    let accountId: UUID?
    let transferTargetAccountId: UUID?
    let transferTargetAccountName: String?
    let creditPaymentAccountId: UUID?
    let categoryId: UUID?
}

struct BackupExpenseSplit: Codable, Equatable {
    let id: UUID
    let transactionTitle: String
    let totalAmount: Double
    let myShare: Double
    let includeMe: Bool
    let myPinnedAmount: Double?
    let modeRaw: String
    let taxModeRaw: String
    let taxValue: Double
    let serviceModeRaw: String
    let serviceValue: Double
    let discountModeRaw: String
    let discountValue: Double
    let date: Date
    let accountName: String
    let categoryName: String
    let workspaceId: UUID?
    let participants: [SplitParticipant]
    let items: [SplitLineItem]
    let repayments: [SplitRepayment]
}

struct BackupBudgetShift: Codable, Equatable {
    let id: UUID
    let fromCategoryName: String
    let toCategoryName: String
    let amount: Int
    let date: Date
    let cycleStartDate: Date
    let workspaceId: UUID?
}

struct FinanceBackupPayload: Codable, Equatable {
    let schemaVersion: Int
    let exportedAt: Date
    let upcomingWindowDays: Int
    let activeWorkspaceId: UUID?
    let preferences: BackupPreferences?
    let workspaces: [BackupWorkspace]
    let accounts: [BackupAccount]
    let categories: [BackupCategory]
    let bills: [BackupBill]
    let transactions: [BackupTransaction]
    let splits: [BackupExpenseSplit]
    let budgetShifts: [BackupBudgetShift]

    var isEmpty: Bool {
        workspaces.isEmpty && accounts.isEmpty && categories.isEmpty && bills.isEmpty
            && transactions.isEmpty && splits.isEmpty && budgetShifts.isEmpty
    }
}

struct BackupImportPreview: Equatable {
    let exportedAt: Date
    let currencyCode: String
    let workspacesCount: Int
    let accountsCount: Int
    let categoriesCount: Int
    let billsCount: Int
    let transactionsCount: Int
    let splitsCount: Int
    let budgetShiftsCount: Int
    let sampleTransactions: [BackupTransaction]
}

struct BackupEntityCounts: Equatable {
    var workspaces: Int = 0
    var accounts: Int = 0
    var categories: Int = 0
    var bills: Int = 0
    var transactions: Int = 0
    var splits: Int = 0
    var budgetShifts: Int = 0
}

struct BackupImportImpact: Equatable {
    let current: BackupEntityCounts
    let incoming: BackupEntityCounts
    let mergeAdditions: BackupEntityCounts
    let mergeSkippedTransactions: Int
}

struct BackupImportSummary: Equatable {
    let mode: BackupImportMode
    var workspacesCount: Int = 0
    var accountsCount: Int = 0
    var categoriesCount: Int = 0
    var billsCount: Int = 0
    var transactionsCount: Int = 0
    var splitsCount: Int = 0
    var budgetShiftsCount: Int = 0
    var skippedTransactionsCount: Int = 0
}

enum FinanceBackupService {
    static let currentSchemaVersion = 1

    private static let exportFilenameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func defaultExportFilename(asOf date: Date = .now) -> String {
        "bilo-backup-\(exportFilenameFormatter.string(from: date)).json"
    }

    @MainActor
    static func exportBackupData(
        from context: ModelContext,
        userDefaults: UserDefaults = .standard,
        asOf date: Date = .now
    ) throws -> Data {
        _ = WorkspaceManager.ensureDefaultWorkspace(in: context)

        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let bills = (try? context.fetch(FetchDescriptor<FinanceBill>(sortBy: [SortDescriptor(\.dueDate)]))) ?? []
        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let splits = (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let shifts = (try? context.fetch(FetchDescriptor<BudgetShift>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let prefs = (try? context.fetch(FetchDescriptor<FinancePreferences>()))?.first

        let activeWsIdString = userDefaults.string(forKey: WorkspaceManager.activeWorkspaceKey) ?? ""
        let activeWsId = UUID(uuidString: activeWsIdString)
        let storedWindow = userDefaults.object(forKey: UpcomingBillsWindow.storageKey) as? Int
        let upcomingDays = UpcomingBillsWindow.normalizedDays(storedWindow ?? UpcomingBillsWindow.defaultDays)

        let payload = FinanceBackupPayload(
            schemaVersion: currentSchemaVersion,
            exportedAt: date,
            upcomingWindowDays: upcomingDays,
            activeWorkspaceId: activeWsId,
            preferences: prefs.map { BackupPreferences(cycleStartDay: $0.cycleStartDay, currencyCode: $0.currencyCode) },
            workspaces: workspaces.map { ws in
                BackupWorkspace(
                    id: ws.id,
                    name: ws.name,
                    icon: ws.icon,
                    colorName: ws.colorName,
                    currencyCode: ws.currencyCode,
                    isDefault: ws.isDefault,
                    createdAt: ws.createdAt,
                    cycleStartDay: ws.cycleStartDay,
                    cycleWeekendRuleRaw: ws.cycleWeekendRuleRaw,
                    cycleOverrides: ws.cycleOverrides
                )
            },
            accounts: accounts.map { acc in
                BackupAccount(
                    entityId: acc.ensureEntityId(),
                    name: acc.name,
                    kind: acc.kind,
                    balance: acc.balance,
                    colorName: acc.colorName,
                    workspaceId: acc.workspaceId,
                    creditLimit: acc.creditLimit,
                    statementDay: acc.statementDay,
                    dueDay: acc.dueDay
                )
            },
            categories: categories.map { cat in
                BackupCategory(
                    entityId: cat.ensureEntityId(),
                    name: cat.name,
                    icon: cat.icon,
                    budget: cat.budget,
                    colorName: cat.colorName,
                    workspaceId: cat.workspaceId,
                    trackInSafeToSpend: cat.trackInSafeToSpend
                )
            },
            bills: bills.map { bill in
                BackupBill(
                    entityId: bill.ensureEntityId(),
                    title: bill.title,
                    amount: bill.amount,
                    dueDate: bill.dueDate,
                    frequency: bill.frequency,
                    categoryName: bill.categoryName,
                    accountName: bill.accountName,
                    createdAt: bill.createdAt,
                    workspaceId: bill.workspaceId,
                    accountId: bill.accountId,
                    categoryId: bill.categoryId
                )
            },
            transactions: transactions.map { tx in
                BackupTransaction(
                    title: tx.title,
                    amount: tx.amount,
                    type: tx.type,
                    accountName: tx.accountName,
                    categoryName: tx.categoryName,
                    date: tx.date,
                    isRecurring: tx.isRecurring,
                    workspaceId: tx.workspaceId,
                    splitId: tx.splitId,
                    personalAmount: tx.personalAmount,
                    isCreditCharge: tx.isCreditCharge,
                    installmentMonths: tx.installmentMonths,
                    installmentMonthlyAmount: tx.installmentMonthlyAmount,
                    installmentFee: tx.installmentFee,
                    creditPaymentAccountName: tx.creditPaymentAccountName,
                    creditCategoryBreakdownJSON: tx.creditCategoryBreakdownJSON,
                    billId: tx.billId,
                    accountId: tx.accountId,
                    transferTargetAccountId: tx.transferTargetAccountId,
                    transferTargetAccountName: tx.transferTargetAccountName,
                    creditPaymentAccountId: tx.creditPaymentAccountId,
                    categoryId: tx.categoryId
                )
            },
            splits: splits.map { split in
                BackupExpenseSplit(
                    id: split.id,
                    transactionTitle: split.transactionTitle,
                    totalAmount: split.totalAmount,
                    myShare: split.myShare,
                    includeMe: split.includeMe,
                    myPinnedAmount: split.myPinnedAmount,
                    modeRaw: split.modeRaw,
                    taxModeRaw: split.taxModeRaw,
                    taxValue: split.taxValue,
                    serviceModeRaw: split.serviceModeRaw,
                    serviceValue: split.serviceValue,
                    discountModeRaw: split.discountModeRaw,
                    discountValue: split.discountValue,
                    date: split.date,
                    accountName: split.accountName,
                    categoryName: split.categoryName,
                    workspaceId: split.workspaceId,
                    participants: split.participants,
                    items: split.items,
                    repayments: split.repayments
                )
            },
            budgetShifts: shifts.map { shift in
                BackupBudgetShift(
                    id: shift.id,
                    fromCategoryName: shift.fromCategoryName,
                    toCategoryName: shift.toCategoryName,
                    amount: shift.amount,
                    date: shift.date,
                    cycleStartDate: shift.cycleStartDate,
                    workspaceId: shift.workspaceId
                )
            }
        )

        return try makeEncoder().encode(payload)
    }

    static func decodeBackup(from data: Data) throws -> FinanceBackupPayload {
        let payload = try makeDecoder().decode(FinanceBackupPayload.self, from: data)
        guard payload.schemaVersion <= currentSchemaVersion else {
            throw FinanceBackupError.unsupportedVersion(payload.schemaVersion)
        }
        guard !payload.isEmpty else {
            throw FinanceBackupError.emptyBackup
        }
        return payload
    }

    static func previewBackup(_ payload: FinanceBackupPayload, sampleLimit: Int = 3) -> BackupImportPreview {
        let defaultCurrency = payload.workspaces.first(where: { $0.isDefault })?.currencyCode
            ?? payload.preferences?.currencyCode
            ?? payload.workspaces.first?.currencyCode
            ?? "IDR"
        let recent = payload.transactions
            .sorted { $0.date > $1.date }
            .prefix(max(0, sampleLimit))

        return BackupImportPreview(
            exportedAt: payload.exportedAt,
            currencyCode: defaultCurrency,
            workspacesCount: payload.workspaces.count,
            accountsCount: payload.accounts.count,
            categoriesCount: payload.categories.count,
            billsCount: payload.bills.count,
            transactionsCount: payload.transactions.count,
            splitsCount: payload.splits.count,
            budgetShiftsCount: payload.budgetShifts.count,
            sampleTransactions: Array(recent)
        )
    }

    @MainActor
    static func analyzeImpact(
        _ payload: FinanceBackupPayload,
        against context: ModelContext
    ) -> BackupImportImpact {
        let workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let bills = (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? []
        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let splits = (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>())) ?? []
        let shifts = (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? []

        let current = BackupEntityCounts(
            workspaces: workspaces.count,
            accounts: accounts.count,
            categories: categories.count,
            bills: bills.count,
            transactions: transactions.count,
            splits: splits.count,
            budgetShifts: shifts.count
        )

        let incoming = BackupEntityCounts(
            workspaces: payload.workspaces.count,
            accounts: payload.accounts.count,
            categories: payload.categories.count,
            bills: payload.bills.count,
            transactions: payload.transactions.count,
            splits: payload.splits.count,
            budgetShifts: payload.budgetShifts.count
        )

        let defaultWorkspaceId = workspaces.first(where: { $0.isDefault })?.id ?? UUID()
        var workspaceIdMap: [UUID: UUID] = [:]
        var additions = BackupEntityCounts()
        var skippedTxs = 0

        for ws in payload.workspaces {
            if ws.isDefault {
                workspaceIdMap[ws.id] = defaultWorkspaceId
                continue
            }
            if let existing = workspaces.first(where: { $0.id == ws.id || $0.name.caseInsensitiveCompare(ws.name) == .orderedSame }) {
                workspaceIdMap[ws.id] = existing.id
            } else {
                workspaceIdMap[ws.id] = ws.id
                additions.workspaces += 1
            }
        }

        func mappedWsId(_ original: UUID?) -> UUID {
            guard let original else { return defaultWorkspaceId }
            return workspaceIdMap[original] ?? defaultWorkspaceId
        }

        for acc in payload.accounts {
            let targetWsId = mappedWsId(acc.workspaceId)
            let exists = accounts.contains { existing in
                existing.entityId == acc.entityId
                    || (existing.workspaceId == targetWsId && existing.name.caseInsensitiveCompare(acc.name) == .orderedSame)
            }
            if !exists { additions.accounts += 1 }
        }

        for cat in payload.categories {
            let targetWsId = mappedWsId(cat.workspaceId)
            let exists = categories.contains { existing in
                existing.entityId == cat.entityId
                    || (existing.workspaceId == targetWsId && existing.name.caseInsensitiveCompare(cat.name) == .orderedSame)
            }
            if !exists { additions.categories += 1 }
        }

        for bill in payload.bills {
            if !bills.contains(where: { $0.entityId == bill.entityId }) {
                additions.bills += 1
            }
        }

        for split in payload.splits {
            if !splits.contains(where: { $0.id == split.id }) {
                additions.splits += 1
            }
        }

        for shift in payload.budgetShifts {
            if !shifts.contains(where: { $0.id == shift.id }) {
                additions.budgetShifts += 1
            }
        }

        for tx in payload.transactions {
            let targetWsId = mappedWsId(tx.workspaceId)
            let isDuplicate = transactions.contains { existing in
                let sameWs = (existing.workspaceId ?? defaultWorkspaceId) == targetWsId
                return sameWs
                    && existing.title == tx.title
                    && existing.type == tx.type
                    && existing.accountName == tx.accountName
                    && abs(existing.amount - tx.amount) < 0.001
                    && abs(existing.date.timeIntervalSince(tx.date)) < 1.0
            }
            if isDuplicate {
                skippedTxs += 1
            } else {
                additions.transactions += 1
            }
        }

        return BackupImportImpact(
            current: current,
            incoming: incoming,
            mergeAdditions: additions,
            mergeSkippedTransactions: skippedTxs
        )
    }

    @MainActor
    @discardableResult
    static func restoreBackup(
        _ payload: FinanceBackupPayload,
        mode: BackupImportMode,
        into context: ModelContext,
        userDefaults: UserDefaults = .standard,
        onCommit: (@MainActor (ModelContext) -> Void)? = nil
    ) -> BackupImportSummary {
        switch mode {
        case .replace:
            return restoreReplace(payload, into: context, userDefaults: userDefaults, onCommit: onCommit)
        case .merge:
            return restoreMerge(payload, into: context, onCommit: onCommit)
        }
    }

    @MainActor
    private static func restoreReplace(
        _ payload: FinanceBackupPayload,
        into context: ModelContext,
        userDefaults: UserDefaults,
        onCommit: (@MainActor (ModelContext) -> Void)?
    ) -> BackupImportSummary {
        var summary = BackupImportSummary(mode: .replace)

        for tx in (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? [] { context.delete(tx) }
        for split in (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>())) ?? [] { context.delete(split) }
        for bill in (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? [] { context.delete(bill) }
        for shift in (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? [] { context.delete(shift) }
        for cat in (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? [] { context.delete(cat) }
        for acc in (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? [] { context.delete(acc) }
        for ws in (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [] { context.delete(ws) }
        for pref in (try? context.fetch(FetchDescriptor<FinancePreferences>())) ?? [] { context.delete(pref) }

        var insertedWorkspaces: [FinanceWorkspace] = []
        for ws in payload.workspaces {
            let model = FinanceWorkspace(
                id: ws.id,
                name: ws.isDefault ? FinanceWorkspace.defaultName : ws.name,
                icon: ws.icon,
                colorName: ws.colorName,
                currencyCode: ws.currencyCode,
                isDefault: ws.isDefault,
                createdAt: ws.createdAt,
                cycleStartDay: ws.cycleStartDay,
                cycleWeekendRuleRaw: ws.cycleWeekendRuleRaw
            )
            model.cycleOverrides = ws.cycleOverrides
            context.insert(model)
            insertedWorkspaces.append(model)
        }
        summary.workspacesCount = insertedWorkspaces.count

        let defaultWorkspace: FinanceWorkspace
        if let existingDefault = insertedWorkspaces.first(where: { $0.isDefault }) {
            defaultWorkspace = existingDefault
        } else {
            let created = FinanceWorkspace.makeDefault(currencyCode: payload.preferences?.currencyCode ?? "IDR")
            context.insert(created)
            insertedWorkspaces.append(created)
            defaultWorkspace = created
        }

        let prefCurrency = payload.preferences?.currencyCode ?? defaultWorkspace.currencyCode
        let prefCycleDay = payload.preferences?.cycleStartDay ?? defaultWorkspace.cycleStartDay ?? 1
        context.insert(FinancePreferences(cycleStartDay: prefCycleDay, currencyCode: prefCurrency))

        for acc in payload.accounts {
            context.insert(
                FinanceAccount(
                    entityId: acc.entityId,
                    name: acc.name,
                    kind: acc.kind,
                    balance: acc.balance,
                    colorName: acc.colorName,
                    workspaceId: acc.workspaceId ?? defaultWorkspace.id,
                    creditLimit: acc.creditLimit,
                    statementDay: acc.statementDay,
                    dueDay: acc.dueDay
                )
            )
            summary.accountsCount += 1
        }

        for cat in payload.categories {
            context.insert(
                FinanceCategory(
                    entityId: cat.entityId,
                    name: cat.name,
                    icon: cat.icon,
                    budget: cat.budget,
                    colorName: cat.colorName,
                    workspaceId: cat.workspaceId ?? defaultWorkspace.id,
                    trackInSafeToSpend: cat.trackInSafeToSpend
                )
            )
            summary.categoriesCount += 1
        }

        for bill in payload.bills {
            context.insert(
                FinanceBill(
                    entityId: bill.entityId,
                    title: bill.title,
                    amount: bill.amount,
                    dueDate: bill.dueDate,
                    frequency: bill.frequency,
                    categoryName: bill.categoryName,
                    accountName: bill.accountName,
                    createdAt: bill.createdAt,
                    workspaceId: bill.workspaceId ?? defaultWorkspace.id,
                    accountId: bill.accountId,
                    categoryId: bill.categoryId
                )
            )
            summary.billsCount += 1
        }

        for split in payload.splits {
            context.insert(
                FinanceExpenseSplit(
                    id: split.id,
                    transactionTitle: split.transactionTitle,
                    totalAmount: split.totalAmount,
                    myShare: split.myShare,
                    includeMe: split.includeMe,
                    myPinnedAmount: split.myPinnedAmount,
                    mode: SplitMode(rawValue: split.modeRaw) ?? .equalCustom,
                    taxMode: SplitFeeMode(rawValue: split.taxModeRaw) ?? .percent,
                    taxValue: split.taxValue,
                    serviceMode: SplitFeeMode(rawValue: split.serviceModeRaw) ?? .percent,
                    serviceValue: split.serviceValue,
                    discountMode: SplitFeeMode(rawValue: split.discountModeRaw) ?? .fixed,
                    discountValue: split.discountValue,
                    date: split.date,
                    accountName: split.accountName,
                    categoryName: split.categoryName,
                    workspaceId: split.workspaceId ?? defaultWorkspace.id,
                    participants: split.participants,
                    items: split.items,
                    repayments: split.repayments
                )
            )
            summary.splitsCount += 1
        }

        for shift in payload.budgetShifts {
            context.insert(
                BudgetShift(
                    id: shift.id,
                    fromCategoryName: shift.fromCategoryName,
                    toCategoryName: shift.toCategoryName,
                    amount: shift.amount,
                    date: shift.date,
                    cycleStartDate: shift.cycleStartDate,
                    workspaceId: shift.workspaceId ?? defaultWorkspace.id
                )
            )
            summary.budgetShiftsCount += 1
        }

        for tx in payload.transactions {
            context.insert(makeTransactionModel(from: tx, fallbackWorkspaceId: defaultWorkspace.id))
            summary.transactionsCount += 1
        }

        let resolvedActiveWsId = payload.activeWorkspaceId.flatMap { id in
            insertedWorkspaces.contains(where: { $0.id == id }) ? id : nil
        } ?? defaultWorkspace.id
        userDefaults.set(resolvedActiveWsId.uuidString, forKey: WorkspaceManager.activeWorkspaceKey)
        userDefaults.set(UpcomingBillsWindow.normalizedDays(payload.upcomingWindowDays), forKey: UpcomingBillsWindow.storageKey)

        commitRestore(context: context, activeWorkspaceIdString: resolvedActiveWsId.uuidString, onCommit: onCommit)
        return summary
    }

    @MainActor
    private static func restoreMerge(
        _ payload: FinanceBackupPayload,
        into context: ModelContext,
        onCommit: (@MainActor (ModelContext) -> Void)?
    ) -> BackupImportSummary {
        var summary = BackupImportSummary(mode: .merge)
        let defaultWorkspace = WorkspaceManager.ensureDefaultWorkspace(in: context)

        var workspaces = (try? context.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [defaultWorkspace]
        var accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        var categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        var bills = (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? []
        var splits = (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>())) ?? []
        var shifts = (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? []
        var transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []

        var workspaceIdMap: [UUID: UUID] = [:]
        for ws in payload.workspaces {
            if ws.isDefault {
                workspaceIdMap[ws.id] = defaultWorkspace.id
                continue
            }
            if let existing = workspaces.first(where: { $0.id == ws.id || $0.name.caseInsensitiveCompare(ws.name) == .orderedSame }) {
                workspaceIdMap[ws.id] = existing.id
            } else {
                let created = FinanceWorkspace(
                    id: ws.id,
                    name: ws.name,
                    icon: ws.icon,
                    colorName: ws.colorName,
                    currencyCode: ws.currencyCode,
                    isDefault: false,
                    createdAt: ws.createdAt,
                    cycleStartDay: ws.cycleStartDay,
                    cycleWeekendRuleRaw: ws.cycleWeekendRuleRaw
                )
                created.cycleOverrides = ws.cycleOverrides
                context.insert(created)
                workspaces.append(created)
                workspaceIdMap[ws.id] = created.id
                summary.workspacesCount += 1
            }
        }

        func mappedWorkspaceId(_ original: UUID?) -> UUID {
            guard let original else { return defaultWorkspace.id }
            return workspaceIdMap[original] ?? defaultWorkspace.id
        }

        for acc in payload.accounts {
            let targetWsId = mappedWorkspaceId(acc.workspaceId)
            let exists = accounts.contains { existing in
                existing.entityId == acc.entityId
                    || (existing.workspaceId == targetWsId && existing.name.caseInsensitiveCompare(acc.name) == .orderedSame)
            }
            guard !exists else { continue }
            let created = FinanceAccount(
                entityId: acc.entityId,
                name: acc.name,
                kind: acc.kind,
                balance: acc.balance,
                colorName: acc.colorName,
                workspaceId: targetWsId,
                creditLimit: acc.creditLimit,
                statementDay: acc.statementDay,
                dueDay: acc.dueDay
            )
            context.insert(created)
            accounts.append(created)
            summary.accountsCount += 1
        }

        for cat in payload.categories {
            let targetWsId = mappedWorkspaceId(cat.workspaceId)
            let exists = categories.contains { existing in
                existing.entityId == cat.entityId
                    || (existing.workspaceId == targetWsId && existing.name.caseInsensitiveCompare(cat.name) == .orderedSame)
            }
            guard !exists else { continue }
            let created = FinanceCategory(
                entityId: cat.entityId,
                name: cat.name,
                icon: cat.icon,
                budget: cat.budget,
                colorName: cat.colorName,
                workspaceId: targetWsId,
                trackInSafeToSpend: cat.trackInSafeToSpend
            )
            context.insert(created)
            categories.append(created)
            summary.categoriesCount += 1
        }

        for bill in payload.bills {
            let targetWsId = mappedWorkspaceId(bill.workspaceId)
            let exists = bills.contains { $0.entityId == bill.entityId }
            guard !exists else { continue }
            let created = FinanceBill(
                entityId: bill.entityId,
                title: bill.title,
                amount: bill.amount,
                dueDate: bill.dueDate,
                frequency: bill.frequency,
                categoryName: bill.categoryName,
                accountName: bill.accountName,
                createdAt: bill.createdAt,
                workspaceId: targetWsId,
                accountId: bill.accountId,
                categoryId: bill.categoryId
            )
            context.insert(created)
            bills.append(created)
            summary.billsCount += 1
        }

        for split in payload.splits {
            let targetWsId = mappedWorkspaceId(split.workspaceId)
            guard !splits.contains(where: { $0.id == split.id }) else { continue }
            let created = FinanceExpenseSplit(
                id: split.id,
                transactionTitle: split.transactionTitle,
                totalAmount: split.totalAmount,
                myShare: split.myShare,
                includeMe: split.includeMe,
                myPinnedAmount: split.myPinnedAmount,
                mode: SplitMode(rawValue: split.modeRaw) ?? .equalCustom,
                taxMode: SplitFeeMode(rawValue: split.taxModeRaw) ?? .percent,
                taxValue: split.taxValue,
                serviceMode: SplitFeeMode(rawValue: split.serviceModeRaw) ?? .percent,
                serviceValue: split.serviceValue,
                discountMode: SplitFeeMode(rawValue: split.discountModeRaw) ?? .fixed,
                discountValue: split.discountValue,
                date: split.date,
                accountName: split.accountName,
                categoryName: split.categoryName,
                workspaceId: targetWsId,
                participants: split.participants,
                items: split.items,
                repayments: split.repayments
            )
            context.insert(created)
            splits.append(created)
            summary.splitsCount += 1
        }

        for shift in payload.budgetShifts {
            let targetWsId = mappedWorkspaceId(shift.workspaceId)
            guard !shifts.contains(where: { $0.id == shift.id }) else { continue }
            let created = BudgetShift(
                id: shift.id,
                fromCategoryName: shift.fromCategoryName,
                toCategoryName: shift.toCategoryName,
                amount: shift.amount,
                date: shift.date,
                cycleStartDate: shift.cycleStartDate,
                workspaceId: targetWsId
            )
            context.insert(created)
            shifts.append(created)
            summary.budgetShiftsCount += 1
        }

        let newlyCreatedAccountIds = Set(
            payload.accounts.compactMap { acc in
                accounts.first(where: { $0.entityId == acc.entityId })?.entityId
            }
        )
        let preExistingAccountNames = Set(
            accounts.filter { !newlyCreatedAccountIds.contains($0.entityId ?? UUID()) }.map { $0.name.lowercased() }
        )

        for tx in payload.transactions {
            let targetWsId = mappedWorkspaceId(tx.workspaceId)
            let isDuplicate = transactions.contains { existing in
                let sameWs = (existing.workspaceId ?? defaultWorkspace.id) == targetWsId
                return sameWs
                    && existing.title == tx.title
                    && existing.type == tx.type
                    && existing.accountName == tx.accountName
                    && abs(existing.amount - tx.amount) < 0.001
                    && abs(existing.date.timeIntervalSince(tx.date)) < 1.0
            }
            if isDuplicate {
                summary.skippedTransactionsCount += 1
                continue
            }

            let created = makeTransactionModel(from: tx, fallbackWorkspaceId: targetWsId, overrideWorkspaceId: targetWsId)
            context.insert(created)
            transactions.append(created)

            if preExistingAccountNames.contains(tx.accountName.lowercased()) {
                FinanceLedger.applyBalanceChange(for: created, accounts: accounts, in: context)
            }
            summary.transactionsCount += 1
        }

        commitRestore(context: context, activeWorkspaceIdString: nil, onCommit: onCommit)
        return summary
    }

    private static func makeTransactionModel(
        from tx: BackupTransaction,
        fallbackWorkspaceId: UUID,
        overrideWorkspaceId: UUID? = nil
    ) -> FinanceTransaction {
        FinanceTransaction(
            title: tx.title,
            amount: tx.amount,
            type: tx.type,
            accountName: tx.accountName,
            categoryName: tx.categoryName,
            date: tx.date,
            isRecurring: tx.isRecurring,
            workspaceId: overrideWorkspaceId ?? tx.workspaceId ?? fallbackWorkspaceId,
            splitId: tx.splitId,
            personalAmount: tx.personalAmount,
            isCreditCharge: tx.isCreditCharge,
            installmentMonths: tx.installmentMonths,
            installmentMonthlyAmount: tx.installmentMonthlyAmount,
            installmentFee: tx.installmentFee,
            creditPaymentAccountName: tx.creditPaymentAccountName,
            creditCategoryBreakdownJSON: tx.creditCategoryBreakdownJSON,
            billId: tx.billId,
            accountId: tx.accountId,
            transferTargetAccountId: tx.transferTargetAccountId,
            transferTargetAccountName: tx.transferTargetAccountName,
            creditPaymentAccountId: tx.creditPaymentAccountId,
            categoryId: tx.categoryId
        )
    }

    @MainActor
    private static func commitRestore(
        context: ModelContext,
        activeWorkspaceIdString: String?,
        onCommit: (@MainActor (ModelContext) -> Void)?
    ) {
        if let onCommit {
            onCommit(context)
        } else {
            FinanceSyncEngine.shared.commitAndSync(context, activeWorkspaceIdString: activeWorkspaceIdString)
        }
    }
}
