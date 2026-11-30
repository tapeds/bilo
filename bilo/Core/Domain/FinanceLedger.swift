import Foundation
import SwiftData

struct TransactionDraft {
    var title: String
    var amount: Double
    var type: String
    var accountName: String
    var targetAccountName: String? = nil
    var categoryName: String
    var date: Date = .now
    var workspaceId: UUID? = nil
    var installmentMonths: Int? = nil
    var installmentMonthlyAmount: Double? = nil
    var installmentFee: Double? = nil
    var creditPaymentAccountName: String? = nil
    var creditCategoryBreakdownJSON: String? = nil
}

struct OverspendEvaluation {
    let categoryName: String
    let deficitAmount: Int
    let surplusCategories: [(category: FinanceCategory, availableSurplus: Int)]
    let cycleStartDate: Date
}

@MainActor
struct FinanceLedger {
    let modelContext: ModelContext
    let onCommit: @MainActor (ModelContext) -> Void
    let onRemoveDraft: @MainActor (UUID) -> Void
    let onReset: @MainActor (UUID, ModelContext, CreditNotificationScheduling?) -> Void

    init(
        modelContext: ModelContext,
        onCommit: @escaping @MainActor (ModelContext) -> Void = { FinanceSyncEngine.shared.commitAndSync($0) },
        onRemoveDraft: @escaping @MainActor (UUID) -> Void = { DraftExpenseStore.shared.removeDraft(id: $0) },
        onReset: @escaping @MainActor (UUID, ModelContext, CreditNotificationScheduling?) -> Void = { workspaceId, ctx, scheduler in
            FinanceSyncEngine.shared.handleFactoryReset(
                defaultWorkspaceId: workspaceId,
                in: ctx,
                notificationScheduler: scheduler
            )
        }
    ) {
        self.modelContext = modelContext
        self.onCommit = onCommit
        self.onRemoveDraft = onRemoveDraft
        self.onReset = onReset
    }

    func commit() {
        onCommit(modelContext)
    }

    func evaluateOverspend(
        categoryName: String,
        amount: Double,
        date: Date,
        isCreditAccount: Bool,
        splitDraft: ExpenseSplitDraft? = nil,
        workspace: FinanceWorkspace?,
        preferences: FinancePreferences?,
        calendar: Calendar = .current
    ) -> OverspendEvaluation? {
        guard !isCreditAccount, amount > 0 else { return nil }

        let allCategories = (try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let allTransactions = (try? modelContext.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let allShifts = (try? modelContext.fetch(FetchDescriptor<BudgetShift>())) ?? []

        let snapshot = WorkspaceSnapshot.build(
            workspace: workspace,
            preferences: preferences,
            transactions: allTransactions,
            categories: allCategories,
            shifts: allShifts,
            referenceDate: date,
            calendar: calendar
        )

        guard let targetCategory = snapshot.categories.first(where: { $0.name == categoryName }),
              targetCategory.budget > 0 else {
            return nil
        }

        let cycleSpent = Double(snapshot.spendingSummary.spentByCategory[categoryName] ?? 0)
        let effectiveBudget = snapshot.effectiveBudget(for: targetCategory)
        let personalImpact: Double
        if let splitDraft, splitDraft.isActive {
            personalImpact = ExpenseSplitCalculator.calculate(draft: splitDraft, transactionTotal: amount).myShare
        } else {
            personalImpact = amount
        }

        let remainingAfterTx = Double(effectiveBudget) - cycleSpent - personalImpact
        guard remainingAfterTx < 0 else { return nil }

        let deficit = abs(remainingAfterTx).roundedInt
        var surplusList: [(category: FinanceCategory, availableSurplus: Int)] = []
        for other in snapshot.categories where other.name != categoryName && other.budget > 0 {
            let otherEffective = snapshot.effectiveBudget(for: other)
            let otherSpent = snapshot.spendingSummary.spentByCategory[other.name] ?? 0
            let otherRemaining = otherEffective - otherSpent
            if otherRemaining > 0 {
                surplusList.append((category: other, availableSurplus: otherRemaining))
            }
        }
        surplusList.sort { $0.availableSurplus > $1.availableSurplus }

        return OverspendEvaluation(
            categoryName: categoryName,
            deficitAmount: deficit,
            surplusCategories: surplusList,
            cycleStartDate: snapshot.cycleStart
        )
    }

    @discardableResult
    func recordTransaction(
        _ draft: TransactionDraft,
        splitDraft: ExpenseSplitDraft? = nil,
        recurringFrequency: String? = nil,
        overspendShifts: [(fromCategoryName: String, amount: Int)] = [],
        cycleStartDate: Date? = nil,
        draftId: UUID? = nil
    ) -> FinanceTransaction {
        let accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categories = (try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? []

        let sourceAccount = Self.matchingAccount(id: nil, named: draft.accountName, workspaceId: draft.workspaceId, in: accounts)
        let isCredit = (draft.type == "Expense") && (sourceAccount?.isCreditAccount ?? false)

        let targetAccount: FinanceAccount? = (draft.type == "Transfer")
            ? draft.targetAccountName.flatMap { Self.matchingAccount(id: nil, named: $0, workspaceId: draft.workspaceId, in: accounts) }
            : nil
        let creditTargetAccount: FinanceAccount? = (draft.type == "CreditPayment")
            ? draft.creditPaymentAccountName.flatMap { Self.matchingAccount(id: nil, named: $0, workspaceId: draft.workspaceId, in: accounts) }
            : nil
        let categoryModel = Self.matchingCategory(id: nil, named: draft.categoryName, workspaceId: draft.workspaceId, in: categories)

        let activeFrequency = (draft.type == "Expense" && !isCredit) ? recurringFrequency : nil

        let resolvedTitle: String
        let resolvedCategory: String
        let resolvedTransferTargetName: String?
        if draft.type == "Transfer" {
            let targetName = targetAccount?.name ?? (draft.targetAccountName?.isEmpty == false ? draft.targetAccountName! : "Account")
            resolvedTransferTargetName = targetName
            resolvedTitle = draft.title.isEmpty ? "Transfer: \(draft.accountName) ➔ \(targetName)" : draft.title
            resolvedCategory = "Transfer"
        } else {
            resolvedTransferTargetName = nil
            let trimmed = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            resolvedCategory = draft.categoryName
            resolvedTitle = trimmed.isEmpty ? resolvedCategory : trimmed
        }

        if let cycleStart = cycleStartDate {
            for item in overspendShifts where item.amount > 0 {
                let shift = BudgetShift(
                    fromCategoryName: item.fromCategoryName,
                    toCategoryName: resolvedCategory,
                    amount: item.amount,
                    date: draft.date,
                    cycleStartDate: cycleStart,
                    workspaceId: draft.workspaceId
                )
                modelContext.insert(shift)
            }
        }

        var createdBillId: UUID? = nil
        if let frequency = activeFrequency {
            let bill = FinanceBill(
                title: resolvedTitle,
                amount: draft.amount.roundedInt,
                dueDate: draft.date,
                frequency: frequency,
                categoryName: resolvedCategory,
                accountName: sourceAccount?.name ?? draft.accountName,
                workspaceId: draft.workspaceId,
                accountId: sourceAccount?.ensureEntityId(),
                categoryId: categoryModel?.ensureEntityId()
            )
            createdBillId = bill.ensureEntityId()
            modelContext.insert(bill)
        }

        let hasInstallments = isCredit && (draft.installmentMonths ?? 1) > 1
        let transaction = FinanceTransaction(
            title: resolvedTitle,
            amount: draft.amount,
            type: draft.type,
            accountName: sourceAccount?.name ?? draft.accountName,
            categoryName: resolvedCategory,
            date: draft.date,
            isRecurring: activeFrequency != nil,
            workspaceId: draft.workspaceId,
            isCreditCharge: isCredit,
            installmentMonths: hasInstallments ? draft.installmentMonths : nil,
            installmentMonthlyAmount: hasInstallments ? draft.installmentMonthlyAmount : nil,
            installmentFee: (hasInstallments && (draft.installmentFee ?? 0) > 0) ? draft.installmentFee : nil,
            creditPaymentAccountName: creditTargetAccount?.name ?? draft.creditPaymentAccountName,
            creditCategoryBreakdownJSON: draft.creditCategoryBreakdownJSON,
            billId: createdBillId,
            accountId: sourceAccount?.ensureEntityId(),
            transferTargetAccountId: targetAccount?.ensureEntityId(),
            transferTargetAccountName: resolvedTransferTargetName,
            creditPaymentAccountId: creditTargetAccount?.ensureEntityId(),
            categoryId: categoryModel?.ensureEntityId()
        )
        modelContext.insert(transaction)

        if draft.type == "Expense", let splitDraft, splitDraft.isActive {
            upsertSplit(draft: splitDraft, for: transaction)
        }

        Self.applyBalanceChange(for: transaction, accounts: accounts, in: modelContext)
        onCommit(modelContext)

        if let draftId {
            onRemoveDraft(draftId)
        }

        return transaction
    }

    func updateTransaction(
        _ transaction: FinanceTransaction,
        with draft: TransactionDraft,
        splitDraft: ExpenseSplitDraft? = nil,
        recurringFrequency: String? = nil
    ) {
        guard draft.amount > 0 else { return }

        let accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categories = (try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? []

        let oldTitle = transaction.title
        let oldCategory = transaction.categoryName
        let oldBillId = transaction.billId
        let workspaceId = transaction.workspaceId ?? draft.workspaceId

        Self.reverseBalanceChange(for: transaction, accounts: accounts, in: modelContext)

        let sourceAccount = Self.matchingAccount(id: nil, named: draft.accountName, workspaceId: workspaceId, in: accounts)
        let selectedIsCredit = (draft.type == "Expense") && (sourceAccount?.isCreditAccount ?? false)
        let activeFrequency = (draft.type == "Expense" && !selectedIsCredit) ? recurringFrequency : nil
        let targetAccount: FinanceAccount? = (draft.type == "Transfer")
            ? draft.targetAccountName.flatMap { Self.matchingAccount(id: nil, named: $0, workspaceId: workspaceId, in: accounts) }
            : nil
        let categoryModel = Self.matchingCategory(id: nil, named: draft.categoryName, workspaceId: workspaceId, in: categories)

        transaction.amount = draft.amount
        transaction.type = draft.type
        transaction.accountName = sourceAccount?.name ?? draft.accountName
        transaction.accountId = sourceAccount?.ensureEntityId()
        transaction.date = draft.date
        transaction.isRecurring = activeFrequency != nil
        transaction.isCreditCharge = selectedIsCredit
        if transaction.isCreditCharge {
            transaction.installmentMonths = draft.installmentMonths
            transaction.installmentMonthlyAmount = draft.installmentMonthlyAmount
            transaction.installmentFee = draft.installmentFee
        } else {
            transaction.installmentMonths = nil
            transaction.installmentMonthlyAmount = nil
            transaction.installmentFee = nil
        }

        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.type == "Transfer" {
            let targetName = targetAccount?.name ?? (draft.targetAccountName?.isEmpty == false ? draft.targetAccountName! : "Account")
            transaction.transferTargetAccountId = targetAccount?.ensureEntityId()
            transaction.transferTargetAccountName = targetName
            transaction.title = "Transfer: \(transaction.accountName) ➔ \(targetName)"
            transaction.categoryName = "Transfer"
            transaction.categoryId = nil
        } else if draft.type == "CreditPayment" {
            transaction.transferTargetAccountId = nil
            transaction.transferTargetAccountName = nil
            transaction.title = trimmedTitle.isEmpty ? "Paid \(transaction.creditPaymentAccountName ?? "Credit")" : trimmedTitle
        } else {
            transaction.transferTargetAccountId = nil
            transaction.transferTargetAccountName = nil
            transaction.title = trimmedTitle.isEmpty ? draft.categoryName : trimmedTitle
            transaction.categoryName = draft.categoryName
            transaction.categoryId = categoryModel?.ensureEntityId()
        }

        Self.applyBalanceChange(for: transaction, accounts: accounts, in: modelContext)

        if draft.type == "Expense", let splitDraft, splitDraft.isActive {
            upsertSplit(draft: splitDraft, for: transaction)
        } else if draft.type != "Reimbursement" {
            removeSplit(for: transaction)
        }

        if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
            let matchingBills = bills.filter { bill in
                guard Self.sameWorkspace(bill.workspaceId, workspaceId) else { return false }
                if let oldBillId, let billEntityId = bill.entityId, billEntityId == oldBillId {
                    return true
                }
                return (bill.title == oldTitle && (bill.categoryName == oldCategory || bill.categoryName.isEmpty)) ||
                       (bill.title == transaction.title && (bill.categoryName == transaction.categoryName || bill.categoryName.isEmpty))
            }

            if let frequency = activeFrequency {
                if let existingBill = matchingBills.first {
                    existingBill.title = transaction.title
                    existingBill.amount = draft.amount.roundedInt
                    existingBill.frequency = frequency
                    existingBill.categoryName = transaction.categoryName
                    existingBill.categoryId = transaction.categoryId
                    existingBill.accountName = transaction.accountName
                    existingBill.accountId = transaction.accountId
                    transaction.billId = existingBill.ensureEntityId()
                    for extra in matchingBills.dropFirst() {
                        modelContext.delete(extra)
                    }
                } else {
                    let bill = FinanceBill(
                        title: transaction.title,
                        amount: draft.amount.roundedInt,
                        dueDate: draft.date,
                        frequency: frequency,
                        categoryName: transaction.categoryName,
                        accountName: transaction.accountName,
                        workspaceId: workspaceId,
                        accountId: transaction.accountId,
                        categoryId: transaction.categoryId
                    )
                    transaction.billId = bill.ensureEntityId()
                    modelContext.insert(bill)
                }
            } else {
                transaction.billId = nil
                for bill in matchingBills {
                    modelContext.delete(bill)
                }
            }
        }

        onCommit(modelContext)
    }

    func deleteTransaction(_ transaction: FinanceTransaction) {
        let accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []

        Self.reverseBalanceChange(for: transaction, accounts: accounts, in: modelContext)

        if transaction.isRecurring || transaction.billId != nil {
            let title = transaction.title
            let category = transaction.categoryName
            let billId = transaction.billId
            let workspaceId = transaction.workspaceId
            if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
                for bill in bills {
                    guard Self.sameWorkspace(bill.workspaceId, workspaceId) else { continue }
                    let matchesById = billId != nil && bill.entityId == billId
                    let matchesByName = bill.title == title && (bill.categoryName == category || bill.categoryName.isEmpty)
                    if matchesById || matchesByName {
                        modelContext.delete(bill)
                    }
                }
            }
        }

        if transaction.isSplitExpense {
            removeSplit(for: transaction)
        }

        modelContext.delete(transaction)
        onCommit(modelContext)
    }

    @discardableResult
    func confirmDraft(
        _ draft: DraftExpense,
        title: String,
        type: String? = nil,
        categoryName: String,
        accountName: String,
        workspaceId: UUID?
    ) -> FinanceTransaction {
        let resolvedType = type ?? draft.type
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaultCategory = resolvedType == "Income" ? "Salary" : "Food & dining"
        let finalCategory = categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultCategory
            : categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanedTitle.isEmpty ? finalCategory : cleanedTitle
        let resolvedWorkspaceId = workspaceId ?? draft.workspaceId

        let txDraft = TransactionDraft(
            title: finalTitle,
            amount: draft.amount,
            type: resolvedType,
            accountName: accountName,
            categoryName: finalCategory,
            date: draft.date,
            workspaceId: resolvedWorkspaceId
        )
        return recordTransaction(txDraft, draftId: draft.id)
    }

    nonisolated static func targetAccountName(for transaction: FinanceTransaction) -> String? {
        guard transaction.type == "Transfer" else { return nil }
        if let explicit = transaction.transferTargetAccountName, !explicit.isEmpty {
            return explicit
        }
        return legacyTargetAccountName(from: transaction.title)
    }

    nonisolated static func legacyTargetAccountName(from title: String) -> String? {
        let components = title.components(separatedBy: " ➔ ")
        if components.count > 1 {
            let target = components[1].trimmingCharacters(in: .whitespacesAndNewlines)
            return target.isEmpty ? nil : target
        }
        return nil
    }

    nonisolated static func applyBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        adjustBalance(for: transaction, multiplier: 1, accounts: accounts, in: modelContext)
    }

    nonisolated static func reverseBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        adjustBalance(for: transaction, multiplier: -1, accounts: accounts, in: modelContext)
    }

    private nonisolated static func adjustBalance(
        for transaction: FinanceTransaction,
        multiplier: Int,
        accounts: [FinanceAccount]?,
        in modelContext: ModelContext
    ) {
        let resolvedAccounts = accounts ?? (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let delta = transaction.amount.roundedInt * multiplier

        switch transaction.type {
        case "Expense":
            if let account = matchingAccount(id: transaction.accountId, named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                account.balance -= delta
            }
        case "Income", "Reimbursement":
            if let account = matchingAccount(id: transaction.accountId, named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                account.balance += delta
            }
        case "Transfer":
            if let source = matchingAccount(id: transaction.accountId, named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                source.balance -= delta
            }
            let targetName = targetAccountName(for: transaction) ?? ""
            if let target = matchingAccount(id: transaction.transferTargetAccountId, named: targetName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                target.balance += delta
            }
        case "CreditPayment":
            if let source = matchingAccount(id: transaction.accountId, named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                source.balance -= delta
            }
            if let creditAccount = matchingAccount(
                id: transaction.creditPaymentAccountId,
                named: transaction.creditPaymentAccountName ?? "",
                workspaceId: transaction.workspaceId,
                in: resolvedAccounts
            ) {
                creditAccount.balance += delta
            }
        default:
            break
        }
    }

    nonisolated static func matchingAccount(
        id: UUID?,
        named name: String,
        workspaceId: UUID?,
        in accounts: [FinanceAccount]
    ) -> FinanceAccount? {
        if let id, let byId = accounts.first(where: { $0.entityId == id }) {
            return byId
        }
        guard !name.isEmpty else { return nil }
        if let workspaceId,
           let scoped = accounts.first(where: { $0.name == name && $0.workspaceId == workspaceId }) {
            return scoped
        }
        if let nilScoped = accounts.first(where: { $0.name == name && $0.workspaceId == nil }) {
            return nilScoped
        }
        return accounts.first(where: { $0.name == name })
    }

    nonisolated static func matchingCategory(
        id: UUID?,
        named name: String,
        workspaceId: UUID?,
        in categories: [FinanceCategory]
    ) -> FinanceCategory? {
        if let id, let byId = categories.first(where: { $0.entityId == id }) {
            return byId
        }
        guard !name.isEmpty else { return nil }
        if let workspaceId,
           let scoped = categories.first(where: { $0.name == name && $0.workspaceId == workspaceId }) {
            return scoped
        }
        if let nilScoped = categories.first(where: { $0.name == name && $0.workspaceId == nil }) {
            return nilScoped
        }
        return categories.first(where: { $0.name == name })
    }

    nonisolated static func sameWorkspace(_ lhs: UUID?, _ rhs: UUID?) -> Bool {
        if lhs == nil || rhs == nil { return lhs == rhs }
        return lhs == rhs
    }
}
