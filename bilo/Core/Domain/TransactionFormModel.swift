import Foundation

struct InstallmentPlanTotals: Equatable {
    let total: Double
    let monthly: Double
    let fee: Double
}

struct TransactionFormModel: Equatable {
    static let defaultExpenseCategory = "Food & dining"
    static let defaultIncomeCategory = "Salary"
    static let transferCategory = "Transfer"

    var title: String
    var amountText: String
    var type: TransactionType
    var accountName: String
    var targetAccountName: String
    var categoryName: String
    var date: Date
    var recurringFrequency: RecurringFrequency?
    var installmentMonths: Int
    var installmentFeeText: String
    var installmentMonthlyOverrideText: String

    init(draft: DraftExpense? = nil) {
        if let draft {
            self.title = ""
            self.amountText = MoneyFormatter.formatEditableAmount(draft.amount)
            self.type = TransactionType(rawOrDefault: draft.type)
            self.accountName = draft.accountName
            self.targetAccountName = ""
            self.categoryName = Self.defaultExpenseCategory
            self.date = draft.date
        } else {
            self.title = ""
            self.amountText = "0"
            self.type = .expense
            self.accountName = ""
            self.targetAccountName = ""
            self.categoryName = Self.defaultExpenseCategory
            self.date = .now
        }
        self.recurringFrequency = nil
        self.installmentMonths = 1
        self.installmentFeeText = "0"
        self.installmentMonthlyOverrideText = ""
    }

    init(
        transaction: FinanceTransaction,
        targetAccountName: String? = nil,
        linkedFrequency: RecurringFrequency? = nil
    ) {
        let months = max(transaction.installmentMonths ?? 1, 1)
        let fee = max(transaction.installmentFee ?? 0, 0)
        let principal = months > 1 ? max(transaction.amount - fee, 0) : transaction.amount

        self.title = transaction.title
        self.amountText = MoneyFormatter.formatEditableAmount(principal)
        self.type = TransactionType(rawOrDefault: transaction.type)
        self.accountName = transaction.accountName
        self.targetAccountName = targetAccountName ?? FinanceLedger.targetAccountName(for: transaction) ?? ""
        self.categoryName = transaction.categoryName
        self.date = transaction.date
        self.recurringFrequency = linkedFrequency ?? (transaction.isRecurring ? .monthly : nil)
        self.installmentMonths = months
        self.installmentFeeText = fee > 0 ? String(fee.roundedInt) : "0"
        if months > 1, let monthly = transaction.installmentMonthlyAmount, monthly > 0 {
            let computedMonthly = (transaction.amount / Double(months)).rounded()
            self.installmentMonthlyOverrideText = abs(monthly - computedMonthly) >= 1 ? String(monthly.roundedInt) : ""
        } else {
            self.installmentMonthlyOverrideText = ""
        }
    }

    var principalAmountValue: Double {
        MoneyFormatter.parseDouble(amountText)
    }

    var isAmountValid: Bool {
        principalAmountValue > 0
    }

    func resolvedInstallmentTotals(isCreditAccount: Bool) -> InstallmentPlanTotals {
        let principal = principalAmountValue
        let months = max(installmentMonths, 1)
        guard type == .expense && isCreditAccount && months > 1 else {
            return InstallmentPlanTotals(total: principal, monthly: principal, fee: 0)
        }
        let overrideMonthly = Double(MoneyFormatter.parseInt(installmentMonthlyOverrideText))
        if !installmentMonthlyOverrideText.isEmpty && overrideMonthly > 0 {
            let total = overrideMonthly * Double(months)
            let fee = max(total - principal, 0)
            return InstallmentPlanTotals(total: total, monthly: overrideMonthly, fee: fee)
        }
        let fee = Double(MoneyFormatter.parseInt(installmentFeeText))
        let total = principal + fee
        let monthly = (total / Double(months)).rounded()
        return InstallmentPlanTotals(total: total, monthly: monthly, fee: fee)
    }

    mutating func updateInstallmentFee(_ feeText: String) {
        installmentFeeText = feeText
        installmentMonthlyOverrideText = ""
    }

    mutating func updateInstallmentMonthlyOverride(_ monthlyText: String) {
        installmentMonthlyOverrideText = monthlyText
        let monthly = Double(MoneyFormatter.parseInt(monthlyText))
        let fee = max(monthly * Double(max(installmentMonths, 1)) - principalAmountValue, 0)
        installmentFeeText = String(fee.roundedInt)
    }

    mutating func selectType(_ newType: TransactionType, fallbackExpenseCategory: String?) {
        type = newType
        if newType == .income {
            if categoryName == Self.defaultExpenseCategory || categoryName == Self.transferCategory {
                categoryName = Self.defaultIncomeCategory
            }
        } else if newType == .expense {
            if categoryName == Self.defaultIncomeCategory || categoryName == Self.transferCategory {
                categoryName = fallbackExpenseCategory ?? Self.defaultExpenseCategory
            }
        }
    }

    mutating func syncAccounts(
        availableNames: [String],
        fallbackHint: String? = nil,
        preferredAccountName: String? = nil
    ) {
        guard !availableNames.isEmpty else { return }
        if !availableNames.contains(accountName) {
            if let matched = matchedAccountName(for: accountName, in: availableNames)
                ?? matchedAccountName(for: fallbackHint ?? "", in: availableNames)
                ?? matchedAccountName(for: preferredAccountName ?? "", in: availableNames) {
                accountName = matched
            } else {
                accountName = availableNames[0]
            }
        }
        if targetAccountName.isEmpty || targetAccountName == accountName {
            targetAccountName = availableNames.first(where: { $0 != accountName }) ?? ""
        }
    }

    private func matchedAccountName(for hint: String, in availableNames: [String]) -> String? {
        let cleaned = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return availableNames.first {
            $0.localizedCaseInsensitiveCompare(cleaned) == .orderedSame ||
            $0.localizedCaseInsensitiveContains(cleaned) ||
            cleaned.localizedCaseInsensitiveContains($0)
        }
    }

    mutating func selectAccount(_ newAccount: String, availableNames: [String]) {
        accountName = newAccount
        if targetAccountName == newAccount {
            targetAccountName = availableNames.first(where: { $0 != newAccount }) ?? ""
        }
    }

    mutating func syncInitialCategory(
        availableExpenseCategoryNames: [String],
        availableIncomeCategoryNames: [String] = CategoryStyle.fallbackIncomeCategories.map(\.name),
        draft: DraftExpense? = nil
    ) {
        if let draft,
           let matched = draft.resolvedCategoryName(
               expenseCategories: availableExpenseCategoryNames,
               incomeCategories: availableIncomeCategoryNames
           ) {
            categoryName = matched
            return
        }

        if type == .income {
            categoryName = Self.defaultIncomeCategory
        } else if !availableExpenseCategoryNames.isEmpty && !availableExpenseCategoryNames.contains(categoryName) {
            categoryName = availableExpenseCategoryNames[0]
        }
    }

    mutating func toggleRecurringFrequency(_ frequency: RecurringFrequency) {
        recurringFrequency = (recurringFrequency == frequency) ? nil : frequency
    }

    var resolvedTitleForSave: String {
        if type == .transfer {
            let target = targetAccountName.isEmpty ? "Account" : targetAccountName
            return "Transfer: \(accountName) ➔ \(target)"
        }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? categoryName : cleaned
    }

    var resolvedCategoryForSave: String {
        type == .transfer ? Self.transferCategory : categoryName
    }

    func makeTransactionDraft(isCreditAccount: Bool, workspaceId: UUID?) -> TransactionDraft? {
        guard isAmountValid else { return nil }
        let isCreditExpense = type == .expense && isCreditAccount
        let totals = resolvedInstallmentTotals(isCreditAccount: isCreditAccount)
        let isInstallment = isCreditExpense && installmentMonths > 1
        let finalAmount = isInstallment ? totals.total : principalAmountValue

        return TransactionDraft(
            title: resolvedTitleForSave,
            amount: finalAmount,
            type: type.rawValue,
            accountName: accountName,
            targetAccountName: type == .transfer ? targetAccountName : nil,
            categoryName: resolvedCategoryForSave,
            date: date,
            workspaceId: workspaceId,
            installmentMonths: isInstallment ? installmentMonths : nil,
            installmentMonthlyAmount: isInstallment ? totals.monthly : nil,
            installmentFee: (isInstallment && totals.fee > 0) ? totals.fee : nil
        )
    }
}

struct OverspendAllocationPlan: Equatable {
    let deficitAmount: Int
    let currencyCode: String
    var contributions: [String: Int]

    init(
        deficitAmount: Int,
        currencyCode: String,
        surplusByCategory: [(name: String, availableSurplus: Int)]
    ) {
        self.deficitAmount = deficitAmount
        self.currencyCode = currencyCode
        self.contributions = Self.greedyAutoSplit(deficitAmount: deficitAmount, surplusByCategory: surplusByCategory)
    }

    var totalAllocated: Int {
        contributions.values.reduce(0, +)
    }

    var remainingDeficit: Int {
        max(deficitAmount - totalAllocated, 0)
    }

    var isFullyCovered: Bool {
        totalAllocated >= deficitAmount
    }

    var stepIncrement: Int {
        if currencyCode == "IDR" {
            if deficitAmount >= 1_000_000 {
                return 100_000
            } else if deficitAmount >= 100_000 {
                return 50_000
            } else {
                return 10_000
            }
        }
        return deficitAmount >= 100 ? 25 : 5
    }

    mutating func setContribution(_ amount: Int, for categoryName: String, maxSurplus: Int) {
        contributions[categoryName] = min(max(amount, 0), max(maxSurplus, 0))
    }

    mutating func adjustContribution(by delta: Int, for categoryName: String, maxSurplus: Int) {
        let current = contributions[categoryName] ?? 0
        setContribution(current + delta, for: categoryName, maxSurplus: maxSurplus)
    }

    mutating func resetAutoSplit(surplusByCategory: [(name: String, availableSurplus: Int)]) {
        contributions = Self.greedyAutoSplit(deficitAmount: deficitAmount, surplusByCategory: surplusByCategory)
    }

    private static func greedyAutoSplit(
        deficitAmount: Int,
        surplusByCategory: [(name: String, availableSurplus: Int)]
    ) -> [String: Int] {
        var needed = max(deficitAmount, 0)
        var initial: [String: Int] = [:]
        for item in surplusByCategory {
            if needed <= 0 {
                initial[item.name] = 0
                continue
            }
            let take = min(needed, max(item.availableSurplus, 0))
            initial[item.name] = take
            needed -= take
        }
        return initial
    }
}
