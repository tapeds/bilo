import Foundation
import SwiftData

extension FinanceLedger {
    @discardableResult
    func saveCategory(
        _ existing: FinanceCategory?,
        name: String,
        icon: String,
        budget: Int,
        colorName: String,
        trackInSafeToSpend: Bool,
        workspaceId: UUID?
    ) -> FinanceCategory {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing {
            let oldName = existing.name
            existing.name = trimmed
            existing.budget = budget
            existing.trackInSafeToSpend = budget > 0 ? trackInSafeToSpend : false
            existing.colorName = colorName
            existing.icon = icon
            if oldName != trimmed {
                cascadeCategoryRename(
                    categoryId: existing.entityId,
                    from: oldName,
                    to: trimmed,
                    workspaceId: existing.workspaceId ?? workspaceId
                )
            }
            onCommit(modelContext)
            return existing
        } else {
            let created = FinanceCategory(
                name: trimmed,
                icon: icon,
                budget: budget,
                colorName: colorName,
                workspaceId: workspaceId,
                trackInSafeToSpend: budget > 0 ? trackInSafeToSpend : false
            )
            modelContext.insert(created)
            onCommit(modelContext)
            return created
        }
    }

    func deleteCategory(_ category: FinanceCategory) {
        modelContext.delete(category)
        onCommit(modelContext)
    }

    func setCategorySafeToSpendTracking(_ category: FinanceCategory, tracked: Bool) {
        category.trackInSafeToSpend = tracked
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

    func updateAccount(
        _ account: FinanceAccount,
        name: String,
        kind: String,
        targetBalance: Int,
        colorName: String,
        creditLimit: Int?,
        statementDay: Int?,
        dueDay: Int?,
        workspaceId: UUID?
    ) {
        let oldName = account.name
        account.name = name
        account.kind = kind
        account.colorName = colorName
        account.creditLimit = creditLimit
        account.statementDay = statementDay
        account.dueDay = dueDay
        if oldName != name {
            cascadeAccountRename(
                accountId: account.entityId,
                from: oldName,
                to: name,
                workspaceId: account.workspaceId ?? workspaceId
            )
        }
        if account.balance != targetBalance {
            adjustAccountBalance(account: account, newBalance: targetBalance, workspaceId: workspaceId)
        } else {
            onCommit(modelContext)
        }
    }

    func deleteAccount(_ account: FinanceAccount) {
        modelContext.delete(account)
        onCommit(modelContext)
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
}
