import Foundation
import SwiftData

struct BillSyncService {
    static func syncDueBills(modelContext: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        do {
            let billDescriptor = FetchDescriptor<FinanceBill>()
            var bills = try modelContext.fetch(billDescriptor)

            let accountDescriptor = FetchDescriptor<FinanceAccount>()
            let accounts = try modelContext.fetch(accountDescriptor)

            // If no bills exist yet, migrate any existing recurring transactions into FinanceBill
            if bills.isEmpty {
                let txDescriptor = FetchDescriptor<FinanceTransaction>(
                    predicate: #Predicate<FinanceTransaction> { $0.isRecurring == true }
                )
                let recurringTxs = try modelContext.fetch(txDescriptor)
                var seenTitles = Set<String>()

                for tx in recurringTxs {
                    let key = "\(tx.title)_\(tx.categoryName)"
                    if !seenTitles.contains(key) {
                        seenTitles.insert(key)
                        let newBill = FinanceBill(
                            title: tx.title,
                            amount: Int(tx.amount.rounded()),
                            dueDate: tx.date,
                            frequency: "Monthly",
                            categoryName: tx.categoryName,
                            accountName: tx.accountName
                        )
                        modelContext.insert(newBill)
                        bills.append(newBill)
                    }
                    tx.isRecurring = false
                }
            }

            let allTxDescriptor = FetchDescriptor<FinanceTransaction>()
            let existingTxs = try modelContext.fetch(allTxDescriptor)

            // Process any bills that have reached their due date
            for bill in bills {
                // Prevent infinite loop if dueDate is far in the past: process at most 12 cycles
                var cycleCount = 0
                while calendar.startOfDay(for: bill.dueDate) <= today && cycleCount < 12 {
                    cycleCount += 1
                    let targetAccount = accounts.first(where: { $0.name == bill.accountName }) ?? accounts.first
                    let accountName = targetAccount?.name ?? bill.accountName
                    let billDay = calendar.startOfDay(for: bill.dueDate)

                    // Check if an expense transaction for this bill occurrence was already recorded on billDay
                    let alreadyRecorded = existingTxs.contains { tx in
                        tx.title.lowercased() == bill.title.lowercased() &&
                        Int(tx.amount.rounded()) == bill.amount &&
                        calendar.startOfDay(for: tx.date) == billDay
                    }

                    // If bill was already recorded today, keep it visible on today's calendar until today passes
                    if billDay == today && alreadyRecorded {
                        break
                    }

                    if !alreadyRecorded {
                        // Create the expense transaction for Activity
                        let tx = FinanceTransaction(
                            title: bill.title,
                            amount: Double(bill.amount),
                            type: "Expense",
                            accountName: accountName,
                            categoryName: bill.categoryName,
                            note: "Recurring \(bill.frequency) bill",
                            date: bill.dueDate,
                            isRecurring: true
                        )
                        modelContext.insert(tx)

                        // Deduct amount from account balance
                        if let targetAccount {
                            targetAccount.balance -= bill.amount
                        }
                    }

                    // Advance dueDate to next recurrence
                    let nextDue: Date
                    switch bill.frequency.lowercased() {
                    case "weekly":
                        nextDue = calendar.date(byAdding: .weekOfYear, value: 1, to: bill.dueDate) ?? bill.dueDate
                    case "yearly":
                        nextDue = calendar.date(byAdding: .year, value: 1, to: bill.dueDate) ?? bill.dueDate
                    default: // monthly
                        nextDue = calendar.date(byAdding: .month, value: 1, to: bill.dueDate) ?? bill.dueDate
                    }
                    bill.dueDate = nextDue
                }
            }
            FinanceSyncCoordinator.saveAndSync(modelContext)
        } catch {
            print("Error syncing due bills: \(error)")
        }
    }
}
