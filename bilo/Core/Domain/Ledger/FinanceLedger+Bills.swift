import Foundation
import SwiftData

extension FinanceLedger {
    func deleteBill(_ bill: FinanceBill) {
        let billTitle = bill.title
        let billCategory = bill.categoryName
        let billEntityId = bill.entityId
        let workspaceId = bill.workspaceId

        if let txs = try? modelContext.fetch(FetchDescriptor<FinanceTransaction>()) {
            for tx in txs where Self.sameWorkspace(tx.workspaceId, workspaceId) {
                let matchesById = billEntityId != nil && tx.billId == billEntityId
                let matchesByName = tx.isRecurring && tx.title == billTitle && (billCategory.isEmpty || tx.categoryName == billCategory)
                if matchesById || matchesByName {
                    tx.isRecurring = false
                    tx.billId = nil
                }
            }
        }

        modelContext.delete(bill)
        onCommit(modelContext)
    }

    func updateBill(
        _ bill: FinanceBill,
        title: String,
        amount: Int,
        dueDate: Date,
        frequency: String,
        categoryName: String,
        accountName: String
    ) {
        let accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categories = (try? modelContext.fetch(FetchDescriptor<FinanceCategory>())) ?? []

        let matchedAccount = Self.matchingAccount(id: nil, named: accountName, workspaceId: bill.workspaceId, in: accounts)
        let matchedCategory = Self.matchingCategory(id: nil, named: categoryName, workspaceId: bill.workspaceId, in: categories)

        bill.title = title
        bill.amount = amount
        bill.dueDate = dueDate
        bill.frequency = frequency
        bill.categoryName = matchedCategory?.name ?? categoryName
        bill.categoryId = matchedCategory?.ensureEntityId()
        bill.accountName = matchedAccount?.name ?? accountName
        bill.accountId = matchedAccount?.ensureEntityId()
        onCommit(modelContext)
    }

    func linkedBillFrequency(
        for transaction: FinanceTransaction,
        workspace: FinanceWorkspace?
    ) -> RecurringFrequency? {
        guard transaction.transactionType == .expense,
              let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) else {
            return nil
        }
        let workspaceId = transaction.workspaceId ?? workspace?.id
        if let billId = transaction.billId,
           let matchedById = bills.first(where: { $0.entityId == billId }) {
            return RecurringFrequency(rawValue: matchedById.frequency)
        }
        if let matchedLegacy = bills.first(where: { bill in
            Self.sameWorkspace(bill.workspaceId, workspaceId) &&
            bill.title == transaction.title &&
            (bill.categoryName == transaction.categoryName || bill.categoryName.isEmpty)
        }) {
            return RecurringFrequency(rawValue: matchedLegacy.frequency)
        }
        return nil
    }

    func syncDueBills(asOf referenceDate: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: referenceDate)

        do {
            var bills = try modelContext.fetch(FetchDescriptor<FinanceBill>())
            let accounts = try modelContext.fetch(FetchDescriptor<FinanceAccount>())
            let categories = try modelContext.fetch(FetchDescriptor<FinanceCategory>())
            var hasChanges = false

            if bills.isEmpty {
                let txDescriptor = FetchDescriptor<FinanceTransaction>(
                    predicate: #Predicate<FinanceTransaction> { $0.isRecurring == true }
                )
                let recurringTxs = try modelContext.fetch(txDescriptor)
                var seenKeys = Set<String>()

                for tx in recurringTxs {
                    let wsKey = tx.workspaceId?.uuidString ?? "nil"
                    let key = "\(wsKey)_\(tx.title)_\(tx.categoryName)"
                    if !seenKeys.contains(key) {
                        seenKeys.insert(key)
                        let newBill = FinanceBill(
                            title: tx.title,
                            amount: tx.amount.roundedInt,
                            dueDate: tx.date,
                            frequency: "Monthly",
                            categoryName: tx.categoryName,
                            accountName: tx.accountName,
                            workspaceId: tx.workspaceId,
                            accountId: tx.accountId,
                            categoryId: tx.categoryId
                        )
                        tx.billId = newBill.ensureEntityId()
                        modelContext.insert(newBill)
                        bills.append(newBill)
                        hasChanges = true
                    }
                    tx.isRecurring = false
                }
            }

            let existingTxs = try modelContext.fetch(FetchDescriptor<FinanceTransaction>())

            struct BillTxKey: Hashable {
                let workspaceId: UUID?
                let titleLower: String
                let amount: Int
                let day: Date
            }

            var recordedTxKeys = Set<BillTxKey>(
                existingTxs.map {
                    BillTxKey(
                        workspaceId: $0.workspaceId,
                        titleLower: $0.title.lowercased(),
                        amount: $0.amount.roundedInt,
                        day: calendar.startOfDay(for: $0.date)
                    )
                }
            )

            for bill in bills {
                var cycleCount = 0
                while calendar.startOfDay(for: bill.dueDate) <= today && cycleCount < 12 {
                    cycleCount += 1

                    let wsAccounts = accounts.filter { Self.sameWorkspace($0.workspaceId, bill.workspaceId) }
                    let targetAccount = Self.matchingAccount(
                        id: bill.accountId,
                        named: bill.accountName,
                        workspaceId: bill.workspaceId,
                        in: wsAccounts
                    ) ?? wsAccounts.first
                    let accountName = targetAccount?.name ?? bill.accountName
                    let categoryModel = Self.matchingCategory(
                        id: bill.categoryId,
                        named: bill.categoryName,
                        workspaceId: bill.workspaceId,
                        in: categories
                    )
                    let billDay = calendar.startOfDay(for: bill.dueDate)

                    let key = BillTxKey(
                        workspaceId: bill.workspaceId,
                        titleLower: bill.title.lowercased(),
                        amount: bill.amount,
                        day: billDay
                    )
                    let alreadyRecorded = recordedTxKeys.contains(key)

                    if billDay == today && alreadyRecorded {
                        break
                    }

                    if !alreadyRecorded {
                        let isCredit = targetAccount?.isCreditAccount ?? false
                        let tx = FinanceTransaction(
                            title: bill.title,
                            amount: Double(bill.amount),
                            type: "Expense",
                            accountName: accountName,
                            categoryName: bill.categoryName,
                            date: bill.dueDate,
                            isRecurring: true,
                            workspaceId: bill.workspaceId,
                            isCreditCharge: isCredit,
                            billId: bill.ensureEntityId(),
                            accountId: targetAccount?.ensureEntityId(),
                            categoryId: categoryModel?.ensureEntityId()
                        )
                        modelContext.insert(tx)
                        recordedTxKeys.insert(key)
                        Self.applyBalanceChange(for: tx, accounts: accounts, in: modelContext)
                        hasChanges = true
                    }

                    bill.dueDate = bill.nextDueDate(calendar: calendar) ?? bill.dueDate
                    hasChanges = true
                }
            }

            if hasChanges {
                onCommit(modelContext)
            }
        } catch {
            print("Error syncing due bills: \(error)")
        }
    }
}
