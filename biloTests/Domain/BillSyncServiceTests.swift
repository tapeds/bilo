import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct BillSyncServiceTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func syncDueBillsDeductsFromAccountAndCreatesTransaction() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        // Bill due today
        let today = calendar.startOfDay(for: .now)
        let bill = FinanceBill(
            title: "Internet Service",
            amount: 350_000,
            dueDate: today,
            frequency: "Monthly",
            categoryName: "Utilities",
            accountName: "Checking"
        )
        context.insert(bill)

        BillSyncService.syncDueBills(modelContext: context)

        // 1. Account balance must be debited
        #expect(account.balance == 650_000)

        // 2. An expense transaction must be recorded
        let txDescriptor = FetchDescriptor<FinanceTransaction>()
        let transactions = try context.fetch(txDescriptor)
        #expect(transactions.count == 1)
        let tx = transactions.first!
        #expect(tx.title == "Internet Service")
        #expect(tx.amount == 350_000)
        #expect(tx.type == "Expense")
        #expect(tx.accountName == "Checking")
        #expect(tx.categoryName == "Utilities")
        #expect(tx.isRecurring == true)

        // 3. Bill dueDate must be advanced by 1 month
        let expectedNextMonth = calendar.date(byAdding: .month, value: 1, to: today)!
        #expect(calendar.isDate(bill.dueDate, inSameDayAs: expectedNextMonth))
    }

    @Test func futureBillIsNotSyncedUntilDue() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        // Bill due 10 days in the future
        let futureDate = calendar.date(byAdding: .day, value: 10, to: .now)!
        let bill = FinanceBill(
            title: "Future Insurance",
            amount: 200_000,
            dueDate: futureDate,
            frequency: "Monthly",
            categoryName: "Insurance",
            accountName: "Checking"
        )
        context.insert(bill)

        BillSyncService.syncDueBills(modelContext: context)

        // Account balance untouched
        #expect(account.balance == 1_000_000)

        // No transaction generated
        let txDescriptor = FetchDescriptor<FinanceTransaction>()
        let transactions = try context.fetch(txDescriptor)
        #expect(transactions.isEmpty)

        // Due date remains in the future
        #expect(bill.dueDate == futureDate)
    }

    @Test func weeklyAndYearlyBillsAdvanceByCorrectInterval() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Card", kind: "Bank", balance: 500_000)
        context.insert(account)

        let today = calendar.startOfDay(for: .now)

        let weeklyBill = FinanceBill(
            title: "Weekly Milk",
            amount: 50_000,
            dueDate: today,
            frequency: "Weekly",
            categoryName: "Food",
            accountName: "Card"
        )
        let yearlyBill = FinanceBill(
            title: "Annual Domain",
            amount: 150_000,
            dueDate: today,
            frequency: "Yearly",
            categoryName: "Software",
            accountName: "Card"
        )
        context.insert(weeklyBill)
        context.insert(yearlyBill)

        BillSyncService.syncDueBills(modelContext: context)

        // Weekly bill should advance by 7 days
        let expectedNextWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: today)!
        #expect(calendar.isDate(weeklyBill.dueDate, inSameDayAs: expectedNextWeek))

        // Yearly bill should advance by 1 year
        let expectedNextYear = calendar.date(byAdding: .year, value: 1, to: today)!
        #expect(calendar.isDate(yearlyBill.dueDate, inSameDayAs: expectedNextYear))

        // Both amounts debited
        #expect(account.balance == 300_000)
    }

    @Test func migratesExistingRecurringTransactionsWhenBillsTableEmpty() throws {
        let container = try makeContainer()
        let context = container.mainContext

        // Existing recurring transaction in database
        let futureDate = calendar.date(byAdding: .day, value: 14, to: .now)!
        let recurringTx = FinanceTransaction(
            title: "Gym Membership",
            amount: 250_000,
            type: "Expense",
            accountName: "Main Bank",
            categoryName: "Fitness",
            date: futureDate,
            isRecurring: true
        )
        context.insert(recurringTx)

        // Run sync
        BillSyncService.syncDueBills(modelContext: context)

        // Should auto-migrate into FinanceBill
        let billDescriptor = FetchDescriptor<FinanceBill>()
        let bills = try context.fetch(billDescriptor)
        #expect(bills.count == 1)
        let bill = bills.first!
        #expect(bill.title == "Gym Membership")
        #expect(bill.amount == 250_000)
        #expect(bill.categoryName == "Fitness")
        #expect(bill.accountName == "Main Bank")
        #expect(bill.frequency == "Monthly")
    }

    @Test func billCanBeDeletedFromModelContext() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let bill = FinanceBill(title: "Music Sub", amount: 99_000, frequency: "Monthly")
        context.insert(bill)

        var bills = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(bills.count == 1)

        // Delete bill
        context.delete(bill)

        bills = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(bills.isEmpty)
    }

    @Test func billFieldsAreModifiable() throws {
        let bill = FinanceBill(
            title: "Old Title",
            amount: 100_000,
            frequency: "Monthly",
            categoryName: "Misc",
            accountName: "Old Acc"
        )

        let newDue = date(2026, 12, 1)
        bill.title = "New Title"
        bill.amount = 175_000
        bill.dueDate = newDue
        bill.frequency = "Weekly"
        bill.categoryName = "Utilities"
        bill.accountName = "New Acc"

        #expect(bill.title == "New Title")
        #expect(bill.amount == 175_000)
        #expect(bill.dueDate == newDue)
        #expect(bill.frequency == "Weekly")
        #expect(bill.categoryName == "Utilities")
        #expect(bill.accountName == "New Acc")
    }

    @Test func deletingBillDoesNotRecreateBillOrNewActivity() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        let tx = FinanceTransaction(
            title: "Streaming Sub",
            amount: 150_000,
            type: "Expense",
            accountName: "Checking",
            categoryName: "Subscriptions",
            date: .now,
            isRecurring: true
        )
        let bill = FinanceBill(
            title: "Streaming Sub",
            amount: 150_000,
            dueDate: .now,
            frequency: "Monthly",
            categoryName: "Subscriptions",
            accountName: "Checking"
        )
        context.insert(tx)
        context.insert(bill)
        try context.save()

        // User deletes bill via the editor logic
        let billTitle = bill.title
        let billCategory = bill.categoryName
        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        for t in txs where t.title == billTitle && (billCategory.isEmpty || t.categoryName == billCategory) {
            t.isRecurring = false
        }
        context.delete(bill)
        try context.save()

        // Subsequent sync trigger must not recreate bill or new activity
        BillSyncService.syncDueBills(modelContext: context)

        let remainingBills = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(remainingBills.isEmpty)

        let remainingTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(remainingTxs.count == 1)
        #expect(account.balance == 1_000_000)
    }

    @Test func futureRecurringTransactionCreatesBillOnSameDateAndDoesNotDuplicate() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let account = FinanceAccount(name: "Checking", kind: "Bank", balance: 1_000_000)
        context.insert(account)

        // User schedules transaction 3 days from now
        let inThreeDays = calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: .now))!
        let tx = FinanceTransaction(
            title: "Gym Membership",
            amount: 250_000,
            type: "Expense",
            accountName: "Checking",
            categoryName: "Health",
            date: inThreeDays,
            isRecurring: false
        )
        // Bill created with the exact same future date
        let bill = FinanceBill(
            title: "Gym Membership",
            amount: 250_000,
            dueDate: inThreeDays,
            frequency: "Monthly",
            categoryName: "Health",
            accountName: "Checking"
        )
        context.insert(tx)
        context.insert(bill)
        account.balance -= 250_000 // Deducted at time of creation
        try context.save()

        // 1. Sync today: bill dueDate is 3 days in future -> must not sync yet
        BillSyncService.syncDueBills(modelContext: context)
        #expect(account.balance == 750_000)
        var allTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(allTxs.count == 1)
        #expect(calendar.isDate(bill.dueDate, inSameDayAs: inThreeDays))

        // 2. Simulate time passing past due date:
        // When inThreeDays becomes in the past, syncDueBills must detect alreadyRecorded and advance without duplicate
        let pastDate = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))!
        let pastTx = FinanceTransaction(
            title: "Old Membership",
            amount: 100_000,
            type: "Expense",
            accountName: "Checking",
            categoryName: "Health",
            date: pastDate,
            isRecurring: false
        )
        let pastBill = FinanceBill(
            title: "Old Membership",
            amount: 100_000,
            dueDate: pastDate,
            frequency: "Monthly",
            categoryName: "Health",
            accountName: "Checking"
        )
        context.insert(pastTx)
        context.insert(pastBill)
        try context.save()

        BillSyncService.syncDueBills(modelContext: context)

        // Old Membership should advance by 1 month without adding a duplicate transaction or deducting balance again
        #expect(account.balance == 750_000)
        allTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(allTxs.count == 2)
        let expectedNextMonth = calendar.date(byAdding: .month, value: 1, to: pastDate)!
        #expect(calendar.isDate(pastBill.dueDate, inSameDayAs: expectedNextMonth))
    }
}
