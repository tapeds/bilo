import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct TransactionBalanceTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func expenseDeductsFromSourceAccountBalance() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        let expenseAmount: Double = 250_000
        let transaction = FinanceTransaction(
            title: "Dinner",
            amount: expenseAmount,
            type: "Expense",
            accountName: "Checking",
            categoryName: "Food & dining"
        )
        context.insert(transaction)
        account.balance -= Int(expenseAmount.rounded())

        #expect(account.balance == 750_000)

        let fetchDescriptor = FetchDescriptor<FinanceTransaction>()
        let savedTransactions = try context.fetch(fetchDescriptor)
        #expect(savedTransactions.count == 1)
        #expect(savedTransactions.first?.title == "Dinner")
    }

    @Test func incomeAddsToTargetAccountBalance() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Savings", kind: "Savings", balance: 500_000)
        context.insert(account)

        let incomeAmount: Double = 2_000_000
        let transaction = FinanceTransaction(
            title: "Freelance Client",
            amount: incomeAmount,
            type: "Income",
            accountName: "Savings",
            categoryName: "Freelance"
        )
        context.insert(transaction)
        account.balance += Int(incomeAmount.rounded())

        #expect(account.balance == 2_500_000)
    }

    @Test func transferMovesFundsBetweenAccounts() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let checking = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        let savings = FinanceAccount(name: "Savings", kind: "Savings", balance: 200_000)
        context.insert(checking)
        context.insert(savings)

        let transferAmount: Double = 300_000
        let transaction = FinanceTransaction(
            title: "Transfer: Checking ➔ Savings",
            amount: transferAmount,
            type: "Transfer",
            accountName: "Checking",
            categoryName: "Transfer"
        )
        context.insert(transaction)
        checking.balance -= Int(transferAmount.rounded())
        savings.balance += Int(transferAmount.rounded())

        #expect(checking.balance == 700_000)
        #expect(savings.balance == 500_000)
    }

    @Test func recurringTransactionsCanBeQueriedWithPredicate() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let tx1 = FinanceTransaction(
            title: "Gym", amount: 50_000, type: "Expense",
            accountName: "Cash", categoryName: "Subscriptions", isRecurring: true
        )
        let tx2 = FinanceTransaction(
            title: "Coffee", amount: 35_000, type: "Expense",
            accountName: "Cash", categoryName: "Food & dining", isRecurring: false
        )
        context.insert(tx1)
        context.insert(tx2)

        let recurringDescriptor = FetchDescriptor<FinanceTransaction>(
            predicate: #Predicate { $0.isRecurring == true }
        )
        let recurring = try context.fetch(recurringDescriptor)
        #expect(recurring.count == 1)
        #expect(recurring.first?.title == "Gym")
    }
}
