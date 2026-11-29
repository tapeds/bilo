import Foundation
import SwiftData

enum UpcomingBillsWindow {
    static let storageKey = "upcomingBillsWindowDays"
    static let defaultDays = 7
    static let presetOptions = [7, 14, 30]

    static func normalizedDays(_ days: Int) -> Int {
        presetOptions.contains(days) ? days : defaultDays
    }

    static func filter(
        _ bills: [FinanceBill],
        days: Int,
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [FinanceBill] {
        let clampedDays = max(days, 1)
        let start = calendar.startOfDay(for: referenceDate)
        guard let end = calendar.date(byAdding: .day, value: clampedDays, to: start) else {
            return []
        }
        return bills.filter { bill in
            let due = calendar.startOfDay(for: bill.dueDate)
            return due >= start && due < end
        }.sorted { $0.dueDate < $1.dueDate }
    }

    static func earliestUpcoming(
        from bills: [FinanceBill],
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> FinanceBill? {
        let start = calendar.startOfDay(for: referenceDate)
        return bills
            .filter { calendar.startOfDay(for: $0.dueDate) >= start }
            .min { $0.dueDate < $1.dueDate }
    }
}

struct BillSyncService {
    static func syncDueBills(modelContext: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        do {
            let billDescriptor = FetchDescriptor<FinanceBill>()
            var bills = try modelContext.fetch(billDescriptor)

            var hasChanges = false
            let accountDescriptor = FetchDescriptor<FinanceAccount>()
            let accounts = try modelContext.fetch(accountDescriptor)
            let accountsByName = Dictionary(accounts.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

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
                        hasChanges = true
                    }
                    tx.isRecurring = false
                }
            }

            let allTxDescriptor = FetchDescriptor<FinanceTransaction>()
            let existingTxs = try modelContext.fetch(allTxDescriptor)

            struct BillTxKey: Hashable {
                let titleLower: String
                let amount: Int
                let day: Date
            }

            var recordedTxKeys = Set<BillTxKey>(
                existingTxs.map {
                    BillTxKey(
                        titleLower: $0.title.lowercased(),
                        amount: Int($0.amount.rounded()),
                        day: calendar.startOfDay(for: $0.date)
                    )
                }
            )

            // Process any bills that have reached their due date
            for bill in bills {
                // Prevent infinite loop if dueDate is far in the past: process at most 12 cycles
                var cycleCount = 0
                while calendar.startOfDay(for: bill.dueDate) <= today && cycleCount < 12 {
                    cycleCount += 1
                    let targetAccount = accountsByName[bill.accountName] ?? accounts.first
                    let accountName = targetAccount?.name ?? bill.accountName
                    let billDay = calendar.startOfDay(for: bill.dueDate)

                    let key = BillTxKey(titleLower: bill.title.lowercased(), amount: bill.amount, day: billDay)
                    let alreadyRecorded = recordedTxKeys.contains(key)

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
                            date: bill.dueDate,
                            isRecurring: true
                        )
                        modelContext.insert(tx)
                        recordedTxKeys.insert(key)

                        // Deduct amount from account balance
                        if let targetAccount {
                            targetAccount.balance -= bill.amount
                        }
                        hasChanges = true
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
                    hasChanges = true
                }
            }
            if hasChanges {
                FinanceSyncCoordinator.saveAndSync(modelContext)
            }
        } catch {
            print("Error syncing due bills: \(error)")
        }
    }
}
