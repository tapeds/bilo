import Foundation
import SwiftData

struct ImportedTransactionRow: Equatable {
    let date: Date
    let title: String
    let amount: Double
    let type: String
    let accountName: String
    let targetAccountName: String?
    let categoryName: String
    let isRecurring: Bool
    let workspaceName: String
    let categoryIcon: String
    let categoryColorName: String
}

extension FinanceLedger {
    func importTransactions(
        _ rows: [ImportedTransactionRow],
        initialSkippedCount: Int = 0,
        defaultWorkspace: FinanceWorkspace
    ) -> CSVImportSummary {
        var workspaces = (try? modelContext.fetch(FetchDescriptor<FinanceWorkspace>())) ?? [defaultWorkspace]
        var accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        var categories = (try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        var existingTransactions = (try? modelContext.fetch(FetchDescriptor<FinanceTransaction>())) ?? []

        var summary = CSVImportSummary(
            importedCount: 0,
            skippedCount: initialSkippedCount,
            createdWorkspacesCount: 0,
            createdAccountsCount: 0,
            createdCategoriesCount: 0
        )

        for row in rows {
            let targetWorkspace: FinanceWorkspace
            if row.workspaceName.isEmpty || row.workspaceName.caseInsensitiveCompare(defaultWorkspace.name) == .orderedSame {
                targetWorkspace = defaultWorkspace
            } else if let existingWs = workspaces.first(where: { $0.name.caseInsensitiveCompare(row.workspaceName) == .orderedSame }) {
                targetWorkspace = existingWs
            } else {
                let newWs = FinanceWorkspace(
                    name: row.workspaceName,
                    currencyCode: defaultWorkspace.currencyCode
                )
                modelContext.insert(newWs)
                workspaces.append(newWs)
                targetWorkspace = newWs
                summary.createdWorkspacesCount += 1
            }

            let isDuplicate = existingTransactions.contains { existing in
                let sameWorkspace = targetWorkspace.matches(workspaceId: existing.workspaceId)
                let sameTitle = existing.title == row.title
                let sameType = existing.type == row.type
                let sameAccount = existing.accountName == row.accountName
                let sameAmount = abs(existing.amount - row.amount) < 0.001
                let sameDate = abs(existing.date.timeIntervalSince(row.date)) < 1.0
                return sameWorkspace && sameTitle && sameType && sameAccount && sameAmount && sameDate
            }

            if isDuplicate {
                summary.skippedCount += 1
                continue
            }

            func ensureAccountExists(named name: String) {
                guard !name.isEmpty,
                      !accounts.contains(where: { targetWorkspace.matches(workspaceId: $0.workspaceId) && $0.name == name }) else { return }
                let newAccount = FinanceAccount(
                    name: name,
                    kind: name.caseInsensitiveCompare("Cash") == .orderedSame ? "Cash" : "Bank",
                    balance: 0,
                    colorName: "mint",
                    workspaceId: targetWorkspace.id
                )
                modelContext.insert(newAccount)
                accounts.append(newAccount)
                summary.createdAccountsCount += 1
            }

            ensureAccountExists(named: row.accountName)
            if row.type == "Transfer", let targetName = row.targetAccountName {
                ensureAccountExists(named: targetName)
            }

            if row.type == "Expense", !row.categoryName.isEmpty {
                let categoryExists = categories.contains { cat in
                    targetWorkspace.matches(workspaceId: cat.workspaceId) && cat.name == row.categoryName
                }
                if !categoryExists {
                    let newCategory = FinanceCategory(
                        name: row.categoryName,
                        icon: row.categoryIcon,
                        budget: 0,
                        colorName: row.categoryColorName,
                        workspaceId: targetWorkspace.id
                    )
                    modelContext.insert(newCategory)
                    categories.append(newCategory)
                    summary.createdCategoriesCount += 1
                }
            }

            let newTx = insertImportedTransaction(
                TransactionDraft(
                    title: row.title,
                    amount: row.amount,
                    type: row.type,
                    accountName: row.accountName,
                    targetAccountName: row.type == "Transfer" ? row.targetAccountName : nil,
                    categoryName: row.categoryName,
                    date: row.date,
                    workspaceId: targetWorkspace.id
                ),
                isRecurring: row.isRecurring,
                accounts: accounts,
                categories: categories
            )
            existingTransactions.append(newTx)
            summary.importedCount += 1
        }

        if summary.importedCount > 0 || summary.createdWorkspacesCount > 0 || summary.createdAccountsCount > 0 || summary.createdCategoriesCount > 0 {
            commit()
        }
        return summary
    }

    @discardableResult
    func insertImportedTransaction(
        _ draft: TransactionDraft,
        isRecurring: Bool,
        accounts: [FinanceAccount],
        categories: [FinanceCategory]
    ) -> FinanceTransaction {
        let sourceAccount = Self.matchingAccount(id: nil, named: draft.accountName, workspaceId: draft.workspaceId, in: accounts)
        let targetAccount: FinanceAccount? = (draft.type == "Transfer")
            ? draft.targetAccountName.flatMap { Self.matchingAccount(id: nil, named: $0, workspaceId: draft.workspaceId, in: accounts) }
            : nil
        let categoryModel = Self.matchingCategory(id: nil, named: draft.categoryName, workspaceId: draft.workspaceId, in: categories)
        let isCredit = (draft.type == "Expense") && (sourceAccount?.isCreditAccount ?? false)

        let tx = FinanceTransaction(
            title: draft.title,
            amount: draft.amount,
            type: draft.type,
            accountName: sourceAccount?.name ?? draft.accountName,
            categoryName: draft.categoryName,
            date: draft.date,
            isRecurring: isRecurring && !isCredit,
            workspaceId: draft.workspaceId,
            isCreditCharge: isCredit,
            accountId: sourceAccount?.ensureEntityId(),
            transferTargetAccountId: targetAccount?.ensureEntityId(),
            transferTargetAccountName: draft.type == "Transfer" ? (targetAccount?.name ?? draft.targetAccountName) : nil,
            categoryId: categoryModel?.ensureEntityId()
        )
        modelContext.insert(tx)
        Self.applyBalanceChange(for: tx, accounts: accounts, in: modelContext)
        return tx
    }

    func updateCurrency(
        for workspace: FinanceWorkspace?,
        to code: String,
        activeWorkspaceId: UUID? = nil,
        fallbackCycleStartDay: Int = 1
    ) {
        let workspaces = (try? modelContext.fetch(FetchDescriptor<FinanceWorkspace>())) ?? []
        let targetWorkspace = workspace ?? workspaces.first(where: { $0.isDefault })
        targetWorkspace?.currencyCode = code

        let isDefaultOrActive = targetWorkspace == nil
            || targetWorkspace?.isDefault == true
            || (activeWorkspaceId != nil && targetWorkspace?.id == activeWorkspaceId)

        if isDefaultOrActive {
            let preferences = (try? modelContext.fetch(FetchDescriptor<FinancePreferences>())) ?? []
            if let preference = preferences.first {
                preference.currencyCode = code
            } else {
                modelContext.insert(FinancePreferences(cycleStartDay: fallbackCycleStartDay, currencyCode: code))
            }
        }

        onCommit(modelContext)
    }

    func deleteWorkspace(_ workspace: FinanceWorkspace) {
        guard !workspace.isDefault else { return }
        let targetId = workspace.id

        if let transactions = try? modelContext.fetch(FetchDescriptor<FinanceTransaction>()) {
            for tx in transactions where tx.workspaceId == targetId { modelContext.delete(tx) }
        }
        if let categories = try? modelContext.fetch(FetchDescriptor<FinanceCategory>()) {
            for cat in categories where cat.workspaceId == targetId { modelContext.delete(cat) }
        }
        if let accounts = try? modelContext.fetch(FetchDescriptor<FinanceAccount>()) {
            for acc in accounts where acc.workspaceId == targetId { modelContext.delete(acc) }
        }
        if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
            for bill in bills where bill.workspaceId == targetId { modelContext.delete(bill) }
        }
        if let splits = try? modelContext.fetch(FetchDescriptor<FinanceExpenseSplit>()) {
            for split in splits where split.workspaceId == targetId { modelContext.delete(split) }
        }
        if let shifts = try? modelContext.fetch(FetchDescriptor<BudgetShift>()) {
            for shift in shifts where shift.workspaceId == targetId { modelContext.delete(shift) }
        }

        modelContext.delete(workspace)
        onCommit(modelContext)
    }

    @discardableResult
    func saveWorkspace(
        _ existing: FinanceWorkspace?,
        name: String,
        icon: String,
        colorName: String,
        currencyCode: String,
        activeWorkspaceIdString: String
    ) -> FinanceWorkspace {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetWorkspace: FinanceWorkspace
        if let existing {
            existing.name = trimmedName
            existing.icon = icon
            existing.colorName = colorName
            existing.currencyCode = currencyCode
            targetWorkspace = existing
        } else {
            let newWs = FinanceWorkspace(
                name: trimmedName,
                icon: icon,
                colorName: colorName,
                currencyCode: currencyCode,
                isDefault: false
            )
            modelContext.insert(newWs)
            targetWorkspace = newWs
        }

        if targetWorkspace.isDefault || targetWorkspace.id.uuidString == activeWorkspaceIdString {
            if let prefs = try? modelContext.fetch(FetchDescriptor<FinancePreferences>()), let first = prefs.first {
                first.currencyCode = currencyCode
            } else {
                modelContext.insert(FinancePreferences(cycleStartDay: 1, currencyCode: currencyCode))
            }
        }

        onCommit(modelContext)
        return targetWorkspace
    }

    func setCycleOverride(
        for workspace: FinanceWorkspace,
        month: CycleMonth,
        date: Date?,
        defaultDate: Date? = nil,
        calendar: Calendar = .current
    ) {
        if let date, let defaultDate, calendar.isDate(date, inSameDayAs: defaultDate) {
            workspace.setCycleOverride(for: month, date: nil, calendar: calendar)
        } else {
            workspace.setCycleOverride(for: month, date: date, calendar: calendar)
        }
        onCommit(modelContext)
    }

    func updateCycleStartDay(_ day: Int, for workspace: FinanceWorkspace) {
        workspace.cycleStartDay = day
        if workspace.isDefault {
            if let prefs = try? modelContext.fetch(FetchDescriptor<FinancePreferences>()), let first = prefs.first {
                first.cycleStartDay = day
            } else {
                modelContext.insert(FinancePreferences(cycleStartDay: day))
            }
        }
        onCommit(modelContext)
    }

    func updateCycleWeekendRule(_ newRule: CycleWeekendRule, for workspace: FinanceWorkspace) {
        workspace.cycleWeekendRule = newRule
        onCommit(modelContext)
    }

    func resetAllData(notificationScheduler: CreditNotificationScheduling? = nil) {
        do {
            for tx in try modelContext.fetch(FetchDescriptor<FinanceTransaction>()) { modelContext.delete(tx) }
            for split in try modelContext.fetch(FetchDescriptor<FinanceExpenseSplit>()) { modelContext.delete(split) }
            for bill in try modelContext.fetch(FetchDescriptor<FinanceBill>()) { modelContext.delete(bill) }
            for shift in try modelContext.fetch(FetchDescriptor<BudgetShift>()) { modelContext.delete(shift) }
            for cat in try modelContext.fetch(FetchDescriptor<FinanceCategory>()) { modelContext.delete(cat) }
            for acc in try modelContext.fetch(FetchDescriptor<FinanceAccount>()) { modelContext.delete(acc) }
            for ws in try modelContext.fetch(FetchDescriptor<FinanceWorkspace>()) { modelContext.delete(ws) }

            let defaultWs = FinanceWorkspace.makeDefault(currencyCode: "IDR")
            modelContext.insert(defaultWs)

            let prefs = try modelContext.fetch(FetchDescriptor<FinancePreferences>())
            for pref in prefs {
                pref.cycleStartDay = 1
                pref.currencyCode = "IDR"
            }
            if prefs.isEmpty {
                modelContext.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))
            }

            onReset(defaultWs.id, modelContext, notificationScheduler)
        } catch {
            print("Failed to reset all data: \(error)")
        }
    }

    nonisolated static func backfillLegacyData(to defaultWorkspaceId: UUID, in context: ModelContext) {
        var needsSave = false

        let categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        for category in categories {
            if category.workspaceId == nil {
                category.workspaceId = defaultWorkspaceId
                needsSave = true
            }
            if category.entityId == nil {
                category.entityId = UUID()
                needsSave = true
            }
        }

        let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        for account in accounts {
            if account.workspaceId == nil {
                account.workspaceId = defaultWorkspaceId
                needsSave = true
            }
            if account.entityId == nil {
                account.entityId = UUID()
                needsSave = true
            }
        }

        let bills = (try? context.fetch(FetchDescriptor<FinanceBill>())) ?? []
        for bill in bills {
            if bill.workspaceId == nil {
                bill.workspaceId = defaultWorkspaceId
                needsSave = true
            }
            if bill.entityId == nil {
                bill.entityId = UUID()
                needsSave = true
            }
            if bill.accountId == nil,
               let acc = matchingAccount(id: nil, named: bill.accountName, workspaceId: bill.workspaceId, in: accounts) {
                bill.accountId = acc.entityId
                needsSave = true
            }
            if bill.categoryId == nil,
               let cat = matchingCategory(id: nil, named: bill.categoryName, workspaceId: bill.workspaceId, in: categories) {
                bill.categoryId = cat.entityId
                needsSave = true
            }
        }

        let splits = (try? context.fetch(FetchDescriptor<FinanceExpenseSplit>())) ?? []
        for split in splits where split.workspaceId == nil {
            split.workspaceId = defaultWorkspaceId
            needsSave = true
        }

        let shifts = (try? context.fetch(FetchDescriptor<BudgetShift>())) ?? []
        for shift in shifts where shift.workspaceId == nil {
            shift.workspaceId = defaultWorkspaceId
            needsSave = true
        }

        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        for tx in transactions {
            if tx.workspaceId == nil {
                tx.workspaceId = defaultWorkspaceId
                needsSave = true
            }
            if tx.accountId == nil,
               let acc = matchingAccount(id: nil, named: tx.accountName, workspaceId: tx.workspaceId, in: accounts) {
                tx.accountId = acc.entityId
                needsSave = true
            }
            if tx.categoryId == nil,
               let cat = matchingCategory(id: nil, named: tx.categoryName, workspaceId: tx.workspaceId, in: categories) {
                tx.categoryId = cat.entityId
                needsSave = true
            }
            if tx.type == "Transfer" {
                if tx.transferTargetAccountName == nil, let parsed = legacyTargetAccountName(from: tx.title) {
                    tx.transferTargetAccountName = parsed
                    needsSave = true
                }
                if tx.transferTargetAccountId == nil,
                   let targetName = tx.transferTargetAccountName,
                   let targetAcc = matchingAccount(id: nil, named: targetName, workspaceId: tx.workspaceId, in: accounts) {
                    tx.transferTargetAccountId = targetAcc.entityId
                    needsSave = true
                }
            }
            if tx.type == "CreditPayment",
               tx.creditPaymentAccountId == nil,
               let creditName = tx.creditPaymentAccountName,
               let creditAcc = matchingAccount(id: nil, named: creditName, workspaceId: tx.workspaceId, in: accounts) {
                tx.creditPaymentAccountId = creditAcc.entityId
                needsSave = true
            }
            if tx.isRecurring, tx.billId == nil,
               let matchedBill = bills.first(where: {
                   sameWorkspace($0.workspaceId, tx.workspaceId)
                   && $0.title == tx.title
                   && ($0.categoryName == tx.categoryName || $0.categoryName.isEmpty)
               }) {
                tx.billId = matchedBill.entityId
                needsSave = true
            }
        }

        if needsSave {
            try? context.save()
        }
    }
}
