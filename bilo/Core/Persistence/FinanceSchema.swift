import SwiftData

enum FinanceSchema {
    static let models: [any PersistentModel.Type] = [
        FinanceCategory.self,
        FinanceAccount.self,
        FinancePreferences.self,
        FinanceTransaction.self,
        FinanceBill.self,
        FinanceWorkspace.self,
        BudgetShift.self,
        FinanceExpenseSplit.self
    ]

    static var schema: Schema {
        Schema(models)
    }
}
