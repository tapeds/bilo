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
    let onCommit: (ModelContext) -> Void

    init(
        modelContext: ModelContext,
        onCommit: @escaping (ModelContext) -> Void = { FinanceSyncEngine.shared.commitAndSync($0) }
    ) {
        self.modelContext = modelContext
        self.onCommit = onCommit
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
            ExpenseSplitService.upsertSplit(draft: splitDraft, for: transaction, in: modelContext)
        }

        Self.applyBalanceChange(for: transaction, accounts: accounts, in: modelContext)
        onCommit(modelContext)

        if let draftId {
            DraftExpenseStore.shared.removeDraft(id: draftId)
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
        if !transaction.isCreditCharge {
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
            ExpenseSplitService.upsertSplit(draft: splitDraft, for: transaction, in: modelContext)
        } else if draft.type != "Reimbursement" {
            ExpenseSplitService.removeSplit(for: transaction, in: modelContext)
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
            ExpenseSplitService.removeSplit(for: transaction, in: modelContext)
        }

        modelContext.delete(transaction)
        onCommit(modelContext)
    }

    func deleteBill(_ bill: FinanceBill) {
        let billTitle = bill.title
        let billCategory = bill.categoryName
        let billEntityId = bill.entityId
        let workspaceId = bill.workspaceId

        if let txs = try? modelContext.fetch(FetchDescriptor<FinanceTransaction>()) {
            for tx in txs where Self.sameWorkspace(tx.workspaceId, workspaceId) {
                let matchesById = billEntityId != nil && tx.billId == billEntityId
                let matchesByName = tx.isRecurring && tx.title == billTitle && (billCategory.isEmpty || tx.categoryName == billCategory)
                if matchesById || matchesByName {
                    tx.isRecurring = false
                    tx.billId = nil
                }
            }
        }

        modelContext.delete(bill)
        onCommit(modelContext)
    }

    @discardableResult
    func createAccount(
        name: String,
        kind: String,
        initialBalance: Int,
        colorName: String,
        workspaceId: UUID?,
        creditLimit: Int? = nil,
        statementDay: Int? = nil,
        dueDay: Int? = nil
    ) -> FinanceAccount {
        let account = FinanceAccount(
            name: name,
            kind: kind,
            balance: 0,
            colorName: colorName,
            workspaceId: workspaceId,
            creditLimit: creditLimit,
            statementDay: statementDay,
            dueDay: dueDay
        )
        let accountEntityId = account.ensureEntityId()
        modelContext.insert(account)

        if initialBalance != 0 {
            let txType = initialBalance > 0 ? "Income" : "Expense"
            let initialTx = FinanceTransaction(
                title: "Initial balance",
                amount: Double(abs(initialBalance)),
                type: txType,
                accountName: name,
                categoryName: "",
                date: .now,
                workspaceId: workspaceId,
                isCreditCharge: account.isCreditAccount && txType == "Expense",
                accountId: accountEntityId
            )
            modelContext.insert(initialTx)
            Self.applyBalanceChange(for: initialTx, accounts: [account], in: modelContext)
        }

        onCommit(modelContext)
        return account
    }

    func adjustAccountBalance(
        account: FinanceAccount,
        newBalance: Int,
        workspaceId: UUID?
    ) {
        let difference = newBalance - account.balance
        guard difference != 0 else { return }

        let txType = difference > 0 ? "Income" : "Expense"
        let adjustmentTx = FinanceTransaction(
            title: "Balance adjustment",
            amount: Double(abs(difference)),
            type: txType,
            accountName: account.name,
            categoryName: "",
            date: .now,
            workspaceId: workspaceId ?? account.workspaceId,
            isCreditCharge: account.isCreditAccount && txType == "Expense",
            accountId: account.ensureEntityId()
        )
        modelContext.insert(adjustmentTx)
        Self.applyBalanceChange(for: adjustmentTx, accounts: [account], in: modelContext)
        onCommit(modelContext)
    }

    @discardableResult
    func recordCreditPayment(
        sourceAccountName: String,
        creditAccount: FinanceAccount,
        amount: Int,
        date: Date,
        workspaceId: UUID?,
        scopedTransactions: [FinanceTransaction]? = nil
    ) -> FinanceTransaction {
        let resolvedWorkspaceId = workspaceId ?? creditAccount.workspaceId
        let allTxs = scopedTransactions ?? ((try? modelContext.fetch(FetchDescriptor<FinanceTransaction>())) ?? []).filter {
            Self.sameWorkspace($0.workspaceId, resolvedWorkspaceId)
        }

        let rawBreakdown = CreditAccountCalculator.categoryBreakdownForPayment(
            paymentAmount: Double(amount),
            account: creditAccount,
            transactions: allTxs,
            referenceDate: date
        )
        let primaryCategory = rawBreakdown.max(by: { $0.value < $1.value })?.key ?? "Credit"
        let breakdownJSON = FinanceTransaction.encodeCreditCategoryBreakdown(rawBreakdown)

        let draft = TransactionDraft(
            title: "Paid \(creditAccount.name)",
            amount: Double(amount),
            type: "CreditPayment",
            accountName: sourceAccountName,
            categoryName: primaryCategory,
            date: date,
            workspaceId: resolvedWorkspaceId,
            creditPaymentAccountName: creditAccount.name,
            creditCategoryBreakdownJSON: breakdownJSON
        )
        return recordTransaction(draft)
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

    func syncDueBills(asOf referenceDate: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: referenceDate)

        do {
            var bills = try modelContext.fetch(FetchDescriptor<FinanceBill>())
            let accounts = try modelContext.fetch(FetchDescriptor<FinanceAccount>())
            let categories = try modelContext.fetch(FetchDescriptor<FinanceCategory>())
            var hasChanges = false

            if bills.isEmpty {
                let txDescriptor = FetchDescriptor<FinanceTransaction>(
                    predicate: #Predicate<FinanceTransaction> { $0.isRecurring == true }
                )
                let recurringTxs = try modelContext.fetch(txDescriptor)
                var seenKeys = Set<String>()

                for tx in recurringTxs {
                    let wsKey = tx.workspaceId?.uuidString ?? "nil"
                    let key = "\(wsKey)_\(tx.title)_\(tx.categoryName)"
                    if !seenKeys.contains(key) {
                        seenKeys.insert(key)
                        let newBill = FinanceBill(
                            title: tx.title,
                            amount: tx.amount.roundedInt,
                            dueDate: tx.date,
                            frequency: "Monthly",
                            categoryName: tx.categoryName,
                            accountName: tx.accountName,
                            workspaceId: tx.workspaceId,
                            accountId: tx.accountId,
                            categoryId: tx.categoryId
                        )
                        tx.billId = newBill.ensureEntityId()
                        modelContext.insert(newBill)
                        bills.append(newBill)
                        hasChanges = true
                    }
                    tx.isRecurring = false
                }
            }

            let existingTxs = try modelContext.fetch(FetchDescriptor<FinanceTransaction>())

            struct BillTxKey: Hashable {
                let workspaceId: UUID?
                let titleLower: String
                let amount: Int
                let day: Date
            }

            var recordedTxKeys = Set<BillTxKey>(
                existingTxs.map {
                    BillTxKey(
                        workspaceId: $0.workspaceId,
                        titleLower: $0.title.lowercased(),
                        amount: $0.amount.roundedInt,
                        day: calendar.startOfDay(for: $0.date)
                    )
                }
            )

            for bill in bills {
                var cycleCount = 0
                while calendar.startOfDay(for: bill.dueDate) <= today && cycleCount < 12 {
                    cycleCount += 1

                    let wsAccounts = accounts.filter { Self.sameWorkspace($0.workspaceId, bill.workspaceId) }
                    let targetAccount = Self.matchingAccount(
                        id: bill.accountId,
                        named: bill.accountName,
                        workspaceId: bill.workspaceId,
                        in: wsAccounts
                    ) ?? wsAccounts.first
                    let accountName = targetAccount?.name ?? bill.accountName
                    let categoryModel = Self.matchingCategory(
                        id: bill.categoryId,
                        named: bill.categoryName,
                        workspaceId: bill.workspaceId,
                        in: categories
                    )
                    let billDay = calendar.startOfDay(for: bill.dueDate)

                    let key = BillTxKey(
                        workspaceId: bill.workspaceId,
                        titleLower: bill.title.lowercased(),
                        amount: bill.amount,
                        day: billDay
                    )
                    let alreadyRecorded = recordedTxKeys.contains(key)

                    if billDay == today && alreadyRecorded {
                        break
                    }

                    if !alreadyRecorded {
                        let isCredit = targetAccount?.isCreditAccount ?? false
                        let tx = FinanceTransaction(
                            title: bill.title,
                            amount: Double(bill.amount),
                            type: "Expense",
                            accountName: accountName,
                            categoryName: bill.categoryName,
                            date: bill.dueDate,
                            isRecurring: true,
                            workspaceId: bill.workspaceId,
                            isCreditCharge: isCredit,
                            billId: bill.ensureEntityId(),
                            accountId: targetAccount?.ensureEntityId(),
                            categoryId: categoryModel?.ensureEntityId()
                        )
                        modelContext.insert(tx)
                        recordedTxKeys.insert(key)
                        Self.applyBalanceChange(for: tx, accounts: accounts, in: modelContext)
                        hasChanges = true
                    }

                    bill.dueDate = bill.nextDueDate(calendar: calendar) ?? bill.dueDate
                    hasChanges = true
                }
            }

            if hasChanges {
                onCommit(modelContext)
            }
        } catch {
            print("Error syncing due bills: \(error)")
        }
    }

    func cascadeAccountRename(
        accountId: UUID? = nil,
        from oldName: String,
        to newName: String,
        workspaceId: UUID? = nil
    ) {
        guard oldName != newName, !oldName.isEmpty, !newName.isEmpty else { return }
        do {
            let transactions = try modelContext.fetch(FetchDescriptor<FinanceTransaction>())
            for tx in transactions {
                if let workspaceId, !Self.sameWorkspace(tx.workspaceId, workspaceId) { continue }

                let matchesSource = (accountId != nil && tx.accountId == accountId) || tx.accountName == oldName
                if matchesSource {
                    tx.accountName = newName
                }

                let matchesCreditTarget = (accountId != nil && tx.creditPaymentAccountId == accountId) || tx.creditPaymentAccountName == oldName
                if matchesCreditTarget {
                    tx.creditPaymentAccountName = newName
                    if tx.type == "CreditPayment" && tx.title == "Paid \(oldName)" {
                        tx.title = "Paid \(newName)"
                    }
                }

                if tx.type == "Transfer" {
                    let matchesTransferTarget = (accountId != nil && tx.transferTargetAccountId == accountId)
                        || tx.transferTargetAccountName == oldName
                        || Self.targetAccountName(for: tx) == oldName
                    if matchesTransferTarget {
                        tx.transferTargetAccountName = newName
                    }
                    if tx.title.contains("Transfer: \(oldName) ➔ ") {
                        tx.title = tx.title.replacingOccurrences(of: "Transfer: \(oldName) ➔ ", with: "Transfer: \(newName) ➔ ")
                    }
                    if tx.title.contains(" ➔ \(oldName)") {
                        tx.title = tx.title.replacingOccurrences(of: " ➔ \(oldName)", with: " ➔ \(newName)")
                    }
                }
            }

            let bills = try modelContext.fetch(FetchDescriptor<FinanceBill>())
            for bill in bills {
                if let workspaceId, !Self.sameWorkspace(bill.workspaceId, workspaceId) { continue }
                if (accountId != nil && bill.accountId == accountId) || bill.accountName == oldName {
                    bill.accountName = newName
                }
            }

            let splits = try modelContext.fetch(FetchDescriptor<FinanceExpenseSplit>())
            for split in splits {
                if let workspaceId, !Self.sameWorkspace(split.workspaceId, workspaceId) { continue }
                if split.accountName == oldName {
                    split.accountName = newName
                }
            }
        } catch {
            print("Failed to cascade account rename: \(error)")
        }
    }

    func cascadeCategoryRename(
        categoryId: UUID? = nil,
        from oldName: String,
        to newName: String,
        workspaceId: UUID? = nil
    ) {
        guard oldName != newName, !oldName.isEmpty, !newName.isEmpty else { return }
        do {
            let transactions = try modelContext.fetch(FetchDescriptor<FinanceTransaction>())
            for tx in transactions {
                if let workspaceId, !Self.sameWorkspace(tx.workspaceId, workspaceId) { continue }
                if (categoryId != nil && tx.categoryId == categoryId) || tx.categoryName == oldName {
                    tx.categoryName = newName
                }
                if tx.title == oldName {
                    tx.title = newName
                }
                if tx.isCreditPayment {
                    var breakdown = tx.creditCategoryBreakdown
                    if let existingAmount = breakdown.removeValue(forKey: oldName) {
                        breakdown[newName, default: 0] += existingAmount
                        tx.creditCategoryBreakdownJSON = FinanceTransaction.encodeCreditCategoryBreakdown(breakdown)
                    }
                }
            }

            let bills = try modelContext.fetch(FetchDescriptor<FinanceBill>())
            for bill in bills {
                if let workspaceId, !Self.sameWorkspace(bill.workspaceId, workspaceId) { continue }
                if (categoryId != nil && bill.categoryId == categoryId) || bill.categoryName == oldName {
                    bill.categoryName = newName
                }
            }

            let splits = try modelContext.fetch(FetchDescriptor<FinanceExpenseSplit>())
            for split in splits {
                if let workspaceId, !Self.sameWorkspace(split.workspaceId, workspaceId) { continue }
                if split.categoryName == oldName {
                    split.categoryName = newName
                }
            }

            let shifts = try modelContext.fetch(FetchDescriptor<BudgetShift>())
            for shift in shifts {
                if let workspaceId, !Self.sameWorkspace(shift.workspaceId, workspaceId) { continue }
                if shift.fromCategoryName == oldName {
                    shift.fromCategoryName = newName
                }
                if shift.toCategoryName == oldName {
                    shift.toCategoryName = newName
                }
            }
        } catch {
            print("Failed to cascade category rename: \(error)")
        }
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

    func resetAllData() {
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
            UserDefaults.standard.set(defaultWs.id.uuidString, forKey: WorkspaceManager.activeWorkspaceKey)
            UserDefaults.standard.set(UpcomingBillsWindow.defaultDays, forKey: UpcomingBillsWindow.storageKey)

            let prefs = try modelContext.fetch(FetchDescriptor<FinancePreferences>())
            for pref in prefs {
                pref.cycleStartDay = 1
                pref.currencyCode = "IDR"
            }
            if prefs.isEmpty {
                modelContext.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))
            }

            try modelContext.save()
            TodayWidgetDataManager.shared.saveSnapshot(.zeroState)
            DraftExpenseStore.shared.clearAll()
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

    nonisolated static func targetAccountName(for transaction: FinanceTransaction) -> String? {
        guard transaction.type == "Transfer" else { return nil }
        if let explicit = transaction.transferTargetAccountName, !explicit.isEmpty {
            return explicit
        }
        return legacyTargetAccountName(from: transaction.title)
    }

    private nonisolated static func legacyTargetAccountName(from title: String) -> String? {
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

    private nonisolated static func matchingAccount(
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

    private nonisolated static func matchingCategory(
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

    private nonisolated static func sameWorkspace(_ lhs: UUID?, _ rhs: UUID?) -> Bool {
        if lhs == nil || rhs == nil { return lhs == rhs }
        return lhs == rhs
    }
}
