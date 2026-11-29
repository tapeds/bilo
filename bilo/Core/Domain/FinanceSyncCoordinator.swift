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
        guard transaction.type == "Transfer" else { return nil }
        let components = transaction.title.components(separatedBy: " ➔ ")
        if components.count > 1 {
            let target = components[1].trimmingCharacters(in: .whitespacesAndNewlines)
            return target.isEmpty ? nil : target
        }
        return nil
    }

    private static func matchingAccount(
        named name: String,
        workspaceId: UUID?,
        in accounts: [FinanceAccount]
    ) -> FinanceAccount? {
        if let workspaceId,
           let scoped = accounts.first(where: { $0.name == name && $0.workspaceId == workspaceId }) {
            return scoped
        }
        if let nilScoped = accounts.first(where: { $0.name == name && $0.workspaceId == nil }) {
            return nilScoped
        }
        return accounts.first(where: { $0.name == name })
    }

    static func applyBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        adjustBalance(for: transaction, multiplier: 1, accounts: accounts, in: modelContext)
    }

    static func reverseBalanceChange(
        for transaction: FinanceTransaction,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        adjustBalance(for: transaction, multiplier: -1, accounts: accounts, in: modelContext)
    }

    private static func adjustBalance(
        for transaction: FinanceTransaction,
        multiplier: Int,
        accounts: [FinanceAccount]?,
        in modelContext: ModelContext
    ) {
        let resolvedAccounts = accounts ?? (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let delta = transaction.amount.roundedInt * multiplier

        switch transaction.type {
        case "Expense":
            if let account = matchingAccount(named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                account.balance -= delta
            }
        case "Income", "Reimbursement":
            if let account = matchingAccount(named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                account.balance += delta
            }
        case "Transfer":
            if let source = matchingAccount(named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                source.balance -= delta
            }
            if let targetName = targetAccountName(for: transaction),
               let target = matchingAccount(named: targetName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                target.balance += delta
            }
        case "CreditPayment":
            if let source = matchingAccount(named: transaction.accountName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                source.balance -= delta
            }
            if let creditName = transaction.creditPaymentAccountName,
               let creditAccount = matchingAccount(named: creditName, workspaceId: transaction.workspaceId, in: resolvedAccounts) {
                creditAccount.balance += delta
            }
        default:
            break
        }
    }

    static func cascadeAccountRename(from oldName: String, to newName: String, in modelContext: ModelContext) {
        guard oldName != newName, !oldName.isEmpty, !newName.isEmpty else { return }
        do {
            let txDescriptor = FetchDescriptor<FinanceTransaction>()
            let transactions = try modelContext.fetch(txDescriptor)
            for tx in transactions {
                if tx.accountName == oldName {
                    tx.accountName = newName
                }
                if tx.creditPaymentAccountName == oldName {
                    tx.creditPaymentAccountName = newName
                }
                if tx.type == "CreditPayment" && tx.title == "Paid \(oldName)" {
                    tx.title = "Paid \(newName)"
                }
                if tx.type == "Transfer" {
                    if tx.title.contains("Transfer: \(oldName) ➔ ") {
                        tx.title = tx.title.replacingOccurrences(of: "Transfer: \(oldName) ➔ ", with: "Transfer: \(newName) ➔ ")
                    }
                    if tx.title.contains(" ➔ \(oldName)") {
                        tx.title = tx.title.replacingOccurrences(of: " ➔ \(oldName)", with: " ➔ \(newName)")
                    }
                }
            }

            let billDescriptor = FetchDescriptor<FinanceBill>()
            let bills = try modelContext.fetch(billDescriptor)
            for bill in bills {
                if bill.accountName == oldName {
                    bill.accountName = newName
                }
            }

            let splitDescriptor = FetchDescriptor<FinanceExpenseSplit>()
            let splits = try modelContext.fetch(splitDescriptor)
            for split in splits {
                if split.accountName == oldName {
                    split.accountName = newName
                }
            }
        } catch {
            print("Failed to cascade account rename: \(error)")
        }
    }

    static func cascadeCategoryRename(from oldName: String, to newName: String, in modelContext: ModelContext) {
        guard oldName != newName, !oldName.isEmpty, !newName.isEmpty else { return }
        do {
            let txDescriptor = FetchDescriptor<FinanceTransaction>()
            let transactions = try modelContext.fetch(txDescriptor)
            for tx in transactions {
                if tx.categoryName == oldName {
                    tx.categoryName = newName
                }
                if tx.title == oldName {
                    tx.title = newName
                }
            }

            let billDescriptor = FetchDescriptor<FinanceBill>()
            let bills = try modelContext.fetch(billDescriptor)
            for bill in bills {
                if bill.categoryName == oldName {
                    bill.categoryName = newName
                }
            }
        } catch {
            print("Failed to cascade category rename: \(error)")
        }
    }

    static func resetAllData(in modelContext: ModelContext) {
        do {
            // Delete all transactions
            let txs = try modelContext.fetch(FetchDescriptor<FinanceTransaction>())
            for tx in txs { modelContext.delete(tx) }

            // Delete all expense splits
            let splits = try modelContext.fetch(FetchDescriptor<FinanceExpenseSplit>())
            for split in splits { modelContext.delete(split) }

            // Delete all bills
            let bills = try modelContext.fetch(FetchDescriptor<FinanceBill>())
            for bill in bills { modelContext.delete(bill) }

            // Delete all categories
            let categories = try modelContext.fetch(FetchDescriptor<FinanceCategory>())
            for cat in categories { modelContext.delete(cat) }

            // Delete all accounts
            let accounts = try modelContext.fetch(FetchDescriptor<FinanceAccount>())
            for acc in accounts { modelContext.delete(acc) }

            // Reset workspaces
            let workspaces = try modelContext.fetch(FetchDescriptor<FinanceWorkspace>())
            for ws in workspaces { modelContext.delete(ws) }
            let defaultWs = FinanceWorkspace.makeDefault(currencyCode: "IDR")
            modelContext.insert(defaultWs)
            UserDefaults.standard.set(defaultWs.id.uuidString, forKey: WorkspaceManager.activeWorkspaceKey)
            UserDefaults.standard.set(UpcomingBillsWindow.defaultDays, forKey: UpcomingBillsWindow.storageKey)

            // Reset preferences to default
            let prefs = try modelContext.fetch(FetchDescriptor<FinancePreferences>())
            for pref in prefs {
                pref.cycleStartDay = 1
                pref.currencyCode = "IDR"
            }
            if prefs.isEmpty {
                modelContext.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))
            }

            try modelContext.save()
            TodayWidgetDataManager.shared.saveSnapshot(.zeroState)
            Task { @MainActor in
                DraftExpenseStore.shared.clearAll()
            }
        } catch {
            print("Failed to reset all data: \(error)")
        }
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
