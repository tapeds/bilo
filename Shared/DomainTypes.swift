import Foundation

enum TransactionType: String, CaseIterable, Sendable, Equatable {
    case expense = "Expense"
    case income = "Income"
    case transfer = "Transfer"
    case reimbursement = "Reimbursement"
    case creditPayment = "CreditPayment"

    static let editableTypes: [TransactionType] = [.expense, .income, .transfer]

    init(rawOrDefault rawValue: String) {
        self = TransactionType(rawValue: rawValue) ?? .expense
    }

    var isEditableType: Bool {
        self == .expense || self == .income || self == .transfer
    }

    var icon: String {
        switch self {
        case .expense: "arrow.up.right"
        case .income: "arrow.down.left"
        case .transfer: "arrow.left.arrow.right"
        case .reimbursement: "person.2.fill"
        case .creditPayment: "creditcard.fill"
        }
    }
}

enum RecurringFrequency: String, CaseIterable, Sendable, Equatable {
    case weekly = "Weekly"
    case monthly = "Monthly"
    case yearly = "Yearly"
}

enum AccountKind: String, CaseIterable, Sendable, Equatable {
    case cash = "Cash"
    case bank = "Bank"
    case eWallet = "E-Wallet"
    case credit = "Credit"
}
