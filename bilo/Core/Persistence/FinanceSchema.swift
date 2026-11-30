import SwiftData

/// Single canonical list of SwiftData models used by both the app container and in-memory test containers.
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
