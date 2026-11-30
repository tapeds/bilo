import Foundation
import SwiftData

struct FinanceSyncCoordinator {
    static func saveAndSync(_ modelContext: ModelContext) {
        do {
            try modelContext.save()
        } catch {
            print("Failed to save ModelContext: \(error)")
        }
        TodayWidgetDataManager.shared.update(from: modelContext)
        CreditNotificationManager.rescheduleReminders(from: modelContext)
    }

    static func targetAccountName(for transaction: FinanceTransaction) -> String? {
        FinanceLedger.targetAccountName(for: transaction)
    }

    static func applyBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        FinanceLedger.applyBalanceChange(for: transaction, accounts: accounts, in: modelContext)
    }

    static func reverseBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        FinanceLedger.reverseBalanceChange(for: transaction, accounts: accounts, in: modelContext)
    }

    @MainActor
    static func cascadeAccountRename(from oldName: String, to newName: String, workspaceId: UUID? = nil, in modelContext: ModelContext) {
        FinanceLedger(modelContext: modelContext).cascadeAccountRename(from: oldName, to: newName, workspaceId: workspaceId)
    }

    @MainActor
    static func cascadeCategoryRename(from oldName: String, to newName: String, workspaceId: UUID? = nil, in modelContext: ModelContext) {
        FinanceLedger(modelContext: modelContext).cascadeCategoryRename(from: oldName, to: newName, workspaceId: workspaceId)
    }

    @MainActor
    static func resetAllData(in modelContext: ModelContext) {
        FinanceLedger(modelContext: modelContext).resetAllData()
    }

    @discardableResult
    static func createAccount(
        name: String,
        kind: String,
        initialBalance: Int,
        colorName: String,
        workspaceId: UUID?,
        creditLimit: Int? = nil,
        statementDay: Int? = nil,
        dueDay: Int? = nil,
        in modelContext: ModelContext
    ) -> FinanceAccount {
        let account = FinanceAccount(
            name: name,
            kind: kind,
            balance: 0,
            colorName: colorName,
            workspaceId: workspaceId,
            creditLimit: creditLimit,
            statementDay: statementDay,
            dueDay: dueDay
        )
        modelContext.insert(account)

        if initialBalance != 0 {
            let txType = initialBalance > 0 ? "Income" : "Expense"
            let initialTx = FinanceTransaction(
                title: "Initial balance",
                amount: Double(abs(initialBalance)),
                type: txType,
                accountName: name,
                categoryName: "",
                date: .now,
                workspaceId: workspaceId,
                isCreditCharge: account.isCreditAccount && txType == "Expense"
            )
            modelContext.insert(initialTx)
            applyBalanceChange(for: initialTx, in: modelContext)
        }

        saveAndSync(modelContext)
        return account
    }

    static func adjustAccountBalance(
        account: FinanceAccount,
        newBalance: Int,
        workspaceId: UUID?,
        in modelContext: ModelContext
    ) {
        let difference = newBalance - account.balance
        guard difference != 0 else { return }

        let txType = difference > 0 ? "Income" : "Expense"
        let adjustmentTx = FinanceTransaction(
            title: "Balance adjustment",
            amount: Double(abs(difference)),
            type: txType,
            accountName: account.name,
            categoryName: "",
            date: .now,
            workspaceId: workspaceId,
            isCreditCharge: account.isCreditAccount && txType == "Expense"
        )
        modelContext.insert(adjustmentTx)
        applyBalanceChange(for: adjustmentTx, in: modelContext)
        saveAndSync(modelContext)
    }
}

enum NetWorthTrend {
    case flat
    case up
    case down
}

struct NetWorthHistoryCalculator {
    static func calculateDailyNetWorth(
        currentTotalAssets: Int,
        cycleStart: Date,
        transactions: [FinanceTransaction],
        asOf: Date = .now,
        calendar: Calendar = .current
    ) -> [Int] {
        let start = calendar.startOfDay(for: cycleStart)
        let end = calendar.startOfDay(for: asOf)
        let dayCount = max(calendar.dateComponents([.day], from: start, to: end).day ?? 0, 0) + 1

        var dailyDelta = Array(repeating: 0, count: dayCount)
        for tx in transactions {
            let txDay = calendar.startOfDay(for: tx.date)
            let offset = calendar.dateComponents([.day], from: start, to: txDay).day ?? 0
            if offset >= 0 && offset < dayCount {
                let amount = tx.amount.roundedInt
                if tx.type == "Income" || tx.type == "Reimbursement" {
                    dailyDelta[offset] += amount
                } else if tx.type == "Expense" {
                    dailyDelta[offset] -= amount
                }
            }
        }

        let totalCycleDelta = dailyDelta.reduce(0, +)
        let startingNetWorth = currentTotalAssets - totalCycleDelta

        var running = startingNetWorth
        var history: [Int] = []
        history.reserveCapacity(dayCount)
        for delta in dailyDelta {
            running += delta
            history.append(running)
        }
        return history
    }

    static func trend(for history: [Int]) -> NetWorthTrend {
        guard let first = history.first, let last = history.last else { return .flat }
        if last > first {
            return .up
        } else if last < first {
            return .down
        } else {
            return .flat
        }
    }
}
