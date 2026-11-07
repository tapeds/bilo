import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct FinanceSyncCoordinatorTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func cascadeAccountRenameUpdatesTransactionsAndBills() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Old Checking", kind: "Bank", balance: 500_000)
        context.insert(account)

        let tx = FinanceTransaction(
            title: "Coffee",
            amount: 35_000,
            type: "Expense",
            accountName: "Old Checking",
            categoryName: "Food & dining"
        )
        context.insert(tx)

        let bill = FinanceBill(
            title: "Internet",
            amount: 400_000,
            categoryName: "Utilities",
            accountName: "Old Checking"
        )
        context.insert(bill)

        let transferTx = FinanceTransaction(
            title: "Transfer: Old Checking ➔ Savings",
            amount: 100_000,
            type: "Transfer",
            accountName: "Old Checking",
            categoryName: "Transfer"
        )
        context.insert(transferTx)

        try context.save()

        // Rename account
        account.name = "Primary Checking"
        FinanceSyncCoordinator.cascadeAccountRename(from: "Old Checking", to: "Primary Checking", in: context)
        FinanceSyncCoordinator.saveAndSync(context)

        #expect(tx.accountName == "Primary Checking")
        #expect(bill.accountName == "Primary Checking")
        #expect(transferTx.accountName == "Primary Checking")
        #expect(transferTx.title == "Transfer: Primary Checking ➔ Savings")
    }

    @Test func cascadeCategoryRenameUpdatesTransactionsAndBills() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let category = FinanceCategory(name: "Food", icon: "fork.knife", budget: 1_000_000)
        context.insert(category)

        let tx1 = FinanceTransaction(
            title: "Food",
            amount: 50_000,
            type: "Expense",
            accountName: "Bank",
            categoryName: "Food"
        )
        let tx2 = FinanceTransaction(
            title: "Fancy Dinner",
            amount: 150_000,
            type: "Expense",
            accountName: "Bank",
            categoryName: "Food"
        )
        context.insert(tx1)
        context.insert(tx2)

        let bill = FinanceBill(
            title: "Meal Prep",
            amount: 200_000,
            categoryName: "Food",
            accountName: "Bank"
        )
        context.insert(bill)

        try context.save()

        // Rename category
        category.name = "Dining & Meals"
        FinanceSyncCoordinator.cascadeCategoryRename(from: "Food", to: "Dining & Meals", in: context)
        FinanceSyncCoordinator.saveAndSync(context)

        #expect(tx1.categoryName == "Dining & Meals")
        #expect(tx1.title == "Dining & Meals") // Default title was category name
        #expect(tx2.categoryName == "Dining & Meals")
        #expect(tx2.title == "Fancy Dinner") // Custom title preserved
        #expect(bill.categoryName == "Dining & Meals")
    }

    @Test func applyAndReverseBalanceForExpense() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        let tx = FinanceTransaction(
            title: "Groceries",
            amount: 250_000,
            type: "Expense",
            accountName: "Checking",
            categoryName: "Food & dining"
        )
        context.insert(tx)

        // Apply
        FinanceSyncCoordinator.applyBalanceChange(for: tx, in: context)
        #expect(account.balance == 750_000)

        // Reverse
        FinanceSyncCoordinator.reverseBalanceChange(for: tx, in: context)
        #expect(account.balance == 1_000_000)
    }

    @Test func applyAndReverseBalanceForIncome() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 500_000)
        context.insert(account)

        let tx = FinanceTransaction(
            title: "Bonus",
            amount: 300_000,
            type: "Income",
            accountName: "Checking",
            categoryName: "Salary"
        )
        context.insert(tx)

        // Apply
        FinanceSyncCoordinator.applyBalanceChange(for: tx, in: context)
        #expect(account.balance == 800_000)

        // Reverse
        FinanceSyncCoordinator.reverseBalanceChange(for: tx, in: context)
        #expect(account.balance == 500_000)
    }

    @Test func applyAndReverseBalanceForTransfer() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let source = FinanceAccount(name: "Wallet", kind: "Cash", balance: 300_000)
        let destination = FinanceAccount(name: "Vault", kind: "Savings", balance: 700_000)
        context.insert(source)
        context.insert(destination)

        let tx = FinanceTransaction(
            title: "Transfer: Wallet ➔ Vault",
            amount: 100_000,
            type: "Transfer",
            accountName: "Wallet",
            categoryName: "Transfer"
        )
        context.insert(tx)

        // Apply
        FinanceSyncCoordinator.applyBalanceChange(for: tx, in: context)
        #expect(source.balance == 200_000)
        #expect(destination.balance == 800_000)

        // Reverse
        FinanceSyncCoordinator.reverseBalanceChange(for: tx, in: context)
        #expect(source.balance == 300_000)
        #expect(destination.balance == 700_000)
    }

    @Test func deletingAccountPreservesHistoricalTransactions() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Old Wallet", kind: "Cash", balance: 50_000)
        context.insert(account)

        let tx = FinanceTransaction(
            title: "Past Lunch",
            amount: 25_000,
            type: "Expense",
            accountName: "Old Wallet",
            categoryName: "Food"
        )
        context.insert(tx)
        try context.save()

        // Delete account
        context.delete(account)
        FinanceSyncCoordinator.saveAndSync(context)

        let remainingTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(remainingTxs.count == 1)
        #expect(remainingTxs.first?.accountName == "Old Wallet")
    }

    @Test func resetAllDataWipesAllModelsAndResetsPreferences() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        let category = FinanceCategory(name: "Shopping", icon: "bag", budget: 500_000, colorName: "pink")
        let tx = FinanceTransaction(title: "Shoes", amount: 120_000, type: "Expense", accountName: "Checking", categoryName: "Shopping")
        let bill = FinanceBill(title: "Gym", amount: 80_000, dueDate: .now, frequency: "Monthly", categoryName: "Shopping", accountName: "Checking")
        let pref = FinancePreferences(cycleStartDay: 15, currencyCode: "USD")

        context.insert(account)
        context.insert(category)
        context.insert(tx)
        context.insert(bill)
        context.insert(pref)
        try context.save()

        // Execute reset
        FinanceSyncCoordinator.resetAllData(in: context)

        let remainingTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let remainingBills = try context.fetch(FetchDescriptor<FinanceBill>())
        let remainingCategories = try context.fetch(FetchDescriptor<FinanceCategory>())
        let remainingAccounts = try context.fetch(FetchDescriptor<FinanceAccount>())
        let preferences = try context.fetch(FetchDescriptor<FinancePreferences>())

        #expect(remainingTxs.isEmpty)
        #expect(remainingBills.isEmpty)
        #expect(remainingCategories.isEmpty)
        #expect(remainingAccounts.isEmpty)
        #expect(preferences.count == 1)
        #expect(preferences.first?.cycleStartDay == 1)
        #expect(preferences.first?.currencyCode == "IDR")
    }

    @Test func createAccountWithInitialBalanceCreatesActivityAndSetsBalance() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceSyncCoordinator.createAccount(
            name: "BCA Checking",
            kind: "Bank",
            initialBalance: 5_000_000,
            colorName: "blue",
            workspaceId: nil,
            in: context
        )

        #expect(account.balance == 5_000_000)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let initialTx = try #require(txs.first)
        #expect(initialTx.title == "Initial balance")
        #expect(initialTx.amount == 5_000_000)
        #expect(initialTx.type == "Income")
        #expect(initialTx.accountName == "BCA Checking")
        #expect(initialTx.categoryName == "")
    }

    @Test func createAccountWithZeroBalanceCreatesNoActivity() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceSyncCoordinator.createAccount(
            name: "Empty Wallet",
            kind: "Cash",
            initialBalance: 0,
            colorName: "gray",
            workspaceId: nil,
            in: context
        )

        #expect(account.balance == 0)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.isEmpty)
    }

    @Test func adjustAccountBalancePositiveCreatesIncomeAdjustment() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Savings", kind: "Bank", balance: 1_000_000)
        context.insert(account)
        try context.save()

        FinanceSyncCoordinator.adjustAccountBalance(
            account: account,
            newBalance: 1_500_000,
            workspaceId: nil,
            in: context
        )

        #expect(account.balance == 1_500_000)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let adjTx = try #require(txs.first)
        #expect(adjTx.title == "Balance adjustment")
        #expect(adjTx.amount == 500_000)
        #expect(adjTx.type == "Income")
        #expect(adjTx.accountName == "Savings")
        #expect(adjTx.categoryName == "")

        // Verify reversing the adjustment reverts the balance
        FinanceSyncCoordinator.reverseBalanceChange(for: adjTx, in: context)
        #expect(account.balance == 1_000_000)
    }

    @Test func adjustAccountBalanceNegativeCreatesExpenseAdjustment() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Savings", kind: "Bank", balance: 1_000_000)
        context.insert(account)
        try context.save()

        FinanceSyncCoordinator.adjustAccountBalance(
            account: account,
            newBalance: 800_000,
            workspaceId: nil,
            in: context
        )

        #expect(account.balance == 800_000)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let adjTx = try #require(txs.first)
        #expect(adjTx.title == "Balance adjustment")
        #expect(adjTx.amount == 200_000)
        #expect(adjTx.type == "Expense")
        #expect(adjTx.accountName == "Savings")
        #expect(adjTx.categoryName == "")

        // Verify reversing the adjustment reverts the balance
        FinanceSyncCoordinator.reverseBalanceChange(for: adjTx, in: context)
        #expect(account.balance == 1_000_000)
    }

    @Test func adjustAccountBalanceSameBalanceDoesNothing() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Savings", kind: "Bank", balance: 1_000_000)
        context.insert(account)
        try context.save()

        FinanceSyncCoordinator.adjustAccountBalance(
            account: account,
            newBalance: 1_000_000,
            workspaceId: nil,
            in: context
        )

        #expect(account.balance == 1_000_000)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.isEmpty)
    }
}
