import SwiftData

enum FinanceSchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [FinanceCategory.self, FinanceAccount.self, FinancePreferences.self, FinanceTransaction.self, FinanceBill.self, FinanceWorkspace.self, BudgetShift.self, FinanceExpenseSplit.self]
    }
}
