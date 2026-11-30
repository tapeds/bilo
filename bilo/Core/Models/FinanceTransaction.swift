import Foundation
import SwiftData

@Model
final class FinanceTransaction {
    var title: String
    var amount: Double
    var type: String
    var accountName: String
    var categoryName: String
    var date: Date
    var isRecurring: Bool
    var workspaceId: UUID?
    var splitId: UUID? = nil
    var personalAmount: Double? = nil
    var isCreditCharge: Bool = false
    var installmentMonths: Int? = nil
    var installmentMonthlyAmount: Double? = nil
    var installmentFee: Double? = nil
    var creditPaymentAccountName: String? = nil
    var creditCategoryBreakdownJSON: String? = nil
    var billId: UUID? = nil
    var accountId: UUID? = nil
    var transferTargetAccountId: UUID? = nil
    var transferTargetAccountName: String? = nil
    var creditPaymentAccountId: UUID? = nil
    var categoryId: UUID? = nil

    init(title: String, amount: Double, type: String, accountName: String, categoryName: String,
         date: Date = .now, isRecurring: Bool = false,
         workspaceId: UUID? = nil,
         splitId: UUID? = nil,
         personalAmount: Double? = nil,
         isCreditCharge: Bool = false,
         installmentMonths: Int? = nil,
         installmentMonthlyAmount: Double? = nil,
         installmentFee: Double? = nil,
         creditPaymentAccountName: String? = nil,
         creditCategoryBreakdownJSON: String? = nil,
         billId: UUID? = nil,
         accountId: UUID? = nil,
         transferTargetAccountId: UUID? = nil,
         transferTargetAccountName: String? = nil,
         creditPaymentAccountId: UUID? = nil,
         categoryId: UUID? = nil) {
        self.title = title
        self.amount = amount
        self.type = type
        self.accountName = accountName
        self.categoryName = categoryName
        self.date = date
        self.isRecurring = isRecurring
        self.workspaceId = workspaceId
        self.splitId = splitId
        self.personalAmount = personalAmount
        self.isCreditCharge = isCreditCharge
        self.installmentMonths = installmentMonths
        self.installmentMonthlyAmount = installmentMonthlyAmount
        self.installmentFee = installmentFee
        self.creditPaymentAccountName = creditPaymentAccountName
        self.creditCategoryBreakdownJSON = creditCategoryBreakdownJSON
        self.billId = billId
        self.accountId = accountId
        self.transferTargetAccountId = transferTargetAccountId
        self.transferTargetAccountName = transferTargetAccountName
        self.creditPaymentAccountId = creditPaymentAccountId
        self.categoryId = categoryId
    }

    var transactionType: TransactionType {
        TransactionType(rawOrDefault: type)
    }

    var effectivePersonalAmount: Double {
        personalAmount ?? amount
    }

    var isSplitExpense: Bool {
        transactionType == .expense && splitId != nil
    }

    var isReimbursement: Bool {
        transactionType == .reimbursement
    }

    var isCreditPayment: Bool {
        transactionType == .creditPayment
    }

    var isInstallment: Bool {
        (installmentMonths ?? 1) > 1
    }

    var effectiveInstallmentMonths: Int {
        max(installmentMonths ?? 1, 1)
    }

    var effectiveMonthlyInstallment: Double {
        guard isInstallment else { return amount }
        if let monthly = installmentMonthlyAmount, monthly > 0 {
            return monthly
        }
        return amount / Double(effectiveInstallmentMonths)
    }

    var creditCategoryBreakdown: [String: Double] {
        guard let json = creditCategoryBreakdownJSON,
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func encodeCreditCategoryBreakdown(_ breakdown: [String: Double]) -> String? {
        guard !breakdown.isEmpty,
              let data = try? JSONEncoder().encode(breakdown),
              let json = String(data: data, encoding: .utf8) else {
            return nil
        }
        return json
    }

    var categoryExpenseContributions: [String: Double] {
        if isCreditPayment {
            let breakdown = creditCategoryBreakdown
            if !breakdown.isEmpty {
                return breakdown
            }
            let fallbackCat = categoryName.isEmpty ? "Credit" : categoryName
            return [fallbackCat: amount]
        }
        return [categoryName: effectivePersonalAmount]
    }

    var isRegularExpense: Bool {
        if isCreditPayment {
            return true
        }
        return type == "Expense"
            && !isCreditCharge
            && title != "Balance adjustment"
            && title != "Initial balance"
    }

    var isRegularIncome: Bool {
        type == "Income" && title != "Balance adjustment" && title != "Initial balance"
    }
}
