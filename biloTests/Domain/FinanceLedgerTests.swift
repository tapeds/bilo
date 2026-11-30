import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct FinanceLedgerTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            FinanceCategory.self,
            FinanceAccount.self,
            FinancePreferences.self,
            FinanceTransaction.self,
            FinanceBill.self,
            FinanceWorkspace.self,
            BudgetShift.self,
            FinanceExpenseSplit.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeLedger(_ context: ModelContext) -> FinanceLedger {
        FinanceLedger(modelContext: context) { ctx in
            try? ctx.save()
        }
    }

    @Test func recordingAndDeletingRecurringExpenseDeletesOnlyItsOwnWorkspaceBill() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let wsA = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsB = FinanceWorkspace(name: "Work", currencyCode: "IDR", isDefault: false)
        let accA = FinanceAccount(name: "Bank", kind: "Bank", balance: 1_000_000, workspaceId: wsA.id)
        let accB = FinanceAccount(name: "Bank", kind: "Bank", balance: 1_000_000, workspaceId: wsB.id)
        let billB = FinanceBill(title: "Internet", amount: 300_000, dueDate: .now, frequency: "Monthly", categoryName: "Utilities", accountName: "Bank", workspaceId: wsB.id)

        context.insert(wsA)
        context.insert(wsB)
        context.insert(accA)
        context.insert(accB)
        context.insert(billB)
        try context.save()

        let txA = ledger.recordTransaction(
            TransactionDraft(
                title: "Internet",
                amount: 300_000,
                type: "Expense",
                accountName: "Bank",
                categoryName: "Utilities",
                workspaceId: wsA.id
            ),
            recurringFrequency: "Monthly"
        )

        #expect(txA.isRecurring == true)
        #expect(txA.billId != nil)
        #expect(accA.balance == 700_000)
        #expect(accB.balance == 1_000_000)

        let billsAfterCreate = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(billsAfterCreate.count == 2)

        ledger.deleteTransaction(txA)

        let billsAfterDelete = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(billsAfterDelete.count == 1)
        #expect(billsAfterDelete.first?.workspaceId == wsB.id)
        #expect(accA.balance == 1_000_000)
    }

    @Test func categoryRenameIsWorkspaceScopedAndUpdatesShiftsSplitsAndCreditBreakdown() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let wsA = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsB = FinanceWorkspace(name: "Travel", currencyCode: "IDR", isDefault: false)
        let catA = FinanceCategory(name: "Food", icon: "fork.knife", budget: 2_000_000, workspaceId: wsA.id)
        let catB = FinanceCategory(name: "Food", icon: "fork.knife", budget: 1_000_000, workspaceId: wsB.id)

        let txA = FinanceTransaction(title: "Lunch", amount: 50_000, type: "Expense", accountName: "Cash", categoryName: "Food", workspaceId: wsA.id, categoryId: catA.entityId)
        let txB = FinanceTransaction(title: "Lunch B", amount: 50_000, type: "Expense", accountName: "Cash", categoryName: "Food", workspaceId: wsB.id, categoryId: catB.entityId)
        let creditPayA = FinanceTransaction(
            title: "Paid CC",
            amount: 100_000,
            type: "CreditPayment",
            accountName: "Bank",
            categoryName: "Food",
            workspaceId: wsA.id,
            creditPaymentAccountName: "CC",
            creditCategoryBreakdownJSON: FinanceTransaction.encodeCreditCategoryBreakdown(["Food": 100_000])
        )
        let shiftA = BudgetShift(fromCategoryName: "Shopping", toCategoryName: "Food", amount: 200_000, cycleStartDate: .now, workspaceId: wsA.id)
        let shiftB = BudgetShift(fromCategoryName: "Shopping", toCategoryName: "Food", amount: 150_000, cycleStartDate: .now, workspaceId: wsB.id)
        let splitA = FinanceExpenseSplit(transactionTitle: "Dinner", totalAmount: 100_000, myShare: 50_000, accountName: "Cash", categoryName: "Food", workspaceId: wsA.id)

        for item in [wsA, wsB] { context.insert(item) }
        for item in [catA, catB] { context.insert(item) }
        for item in [txA, txB, creditPayA] { context.insert(item) }
        for item in [shiftA, shiftB] { context.insert(item) }
        context.insert(splitA)
        try context.save()

        ledger.cascadeCategoryRename(categoryId: catA.entityId, from: "Food", to: "Dining", workspaceId: wsA.id)

        #expect(txA.categoryName == "Dining")
        #expect(txB.categoryName == "Food")
        #expect(shiftA.toCategoryName == "Dining")
        #expect(shiftB.toCategoryName == "Food")
        #expect(splitA.categoryName == "Dining")
        #expect(creditPayA.creditCategoryBreakdown["Dining"] == 100_000)
        #expect(creditPayA.creditCategoryBreakdown["Food"] == nil)
    }

    @Test func syncDueBillsPreservesWorkspaceIdAndCreditFlag() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let wsA = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsB = FinanceWorkspace(name: "Personal CC", currencyCode: "IDR", isDefault: false)
        let accA = FinanceAccount(name: "Card", kind: "Bank", balance: 5_000_000, workspaceId: wsA.id)
        let accB = FinanceAccount(name: "Card", kind: "Credit", balance: 0, workspaceId: wsB.id, creditLimit: 10_000_000)

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let billB = FinanceBill(
            title: "Streaming",
            amount: 150_000,
            dueDate: yesterday,
            frequency: "Monthly",
            categoryName: "Subscriptions",
            accountName: "Card",
            workspaceId: wsB.id,
            accountId: accB.entityId
        )

        context.insert(wsA)
        context.insert(wsB)
        context.insert(accA)
        context.insert(accB)
        context.insert(billB)
        try context.save()

        ledger.syncDueBills()

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let created = try #require(txs.first)
        #expect(created.workspaceId == wsB.id)
        #expect(created.isCreditCharge == true)
        #expect(created.billId == billB.entityId)
        #expect(accA.balance == 5_000_000)
        #expect(accB.balance == -150_000)
    }

    @Test func confirmDraftSetsCreditChargeFlagForCreditAccount() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let creditAcc = FinanceAccount(name: "BCA Visa", kind: "Credit", balance: 0, workspaceId: ws.id, creditLimit: 5_000_000)
        context.insert(ws)
        context.insert(creditAcc)
        try context.save()

        let draft = DraftExpense(amount: 250_000, accountName: "BCA Visa", workspaceId: ws.id)
        let tx = ledger.confirmDraft(
            draft,
            title: "Hotel",
            type: "Expense",
            categoryName: "Travel",
            accountName: "BCA Visa",
            workspaceId: ws.id
        )

        #expect(tx.isCreditCharge == true)
        #expect(tx.accountId == creditAcc.entityId)
        #expect(creditAcc.balance == -250_000)
    }

    @Test func deleteWorkspaceAndResetAllDataRemoveBudgetShiftsAndSplits() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let wsDefault = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsCustom = FinanceWorkspace(name: "Trip", currencyCode: "USD", isDefault: false)
        let shiftDefault = BudgetShift(fromCategoryName: "A", toCategoryName: "B", amount: 100, cycleStartDate: .now, workspaceId: wsDefault.id)
        let shiftCustom = BudgetShift(fromCategoryName: "A", toCategoryName: "B", amount: 200, cycleStartDate: .now, workspaceId: wsCustom.id)
        let splitCustom = FinanceExpenseSplit(transactionTitle: "Dinner", totalAmount: 100, myShare: 50, accountName: "Cash", categoryName: "Food", workspaceId: wsCustom.id)

        context.insert(wsDefault)
        context.insert(wsCustom)
        context.insert(shiftDefault)
        context.insert(shiftCustom)
        context.insert(splitCustom)
        try context.save()

        ledger.deleteWorkspace(wsCustom)

        let remainingShifts = try context.fetch(FetchDescriptor<BudgetShift>())
        let remainingSplits = try context.fetch(FetchDescriptor<FinanceExpenseSplit>())
        #expect(remainingShifts.count == 1)
        #expect(remainingShifts.first?.workspaceId == wsDefault.id)
        #expect(remainingSplits.isEmpty)

        ledger.resetAllData()

        let shiftsAfterReset = try context.fetch(FetchDescriptor<BudgetShift>())
        #expect(shiftsAfterReset.isEmpty)
    }

    @Test func backfillLegacyDataLinksUUIDsWithoutAlteringExistingValues() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let acc1 = FinanceAccount(entityId: nil, name: "Cash", kind: "Cash", balance: 500_000, workspaceId: nil)
        let acc2 = FinanceAccount(entityId: nil, name: "Bank", kind: "Bank", balance: 1_000_000, workspaceId: nil)
        let cat = FinanceCategory(entityId: nil, name: "Food", icon: "fork.knife", budget: 2_000_000, workspaceId: nil)
        let transferTx = FinanceTransaction(title: "Transfer: Cash ➔ Bank", amount: 100_000, type: "Transfer", accountName: "Cash", categoryName: "Transfer", workspaceId: nil)
        let shift = BudgetShift(fromCategoryName: "Other", toCategoryName: "Food", amount: 50_000, cycleStartDate: .now, workspaceId: nil)

        context.insert(ws)
        context.insert(acc1)
        context.insert(acc2)
        context.insert(cat)
        context.insert(transferTx)
        context.insert(shift)
        try context.save()

        FinanceLedger.backfillLegacyData(to: ws.id, in: context)

        #expect(acc1.entityId != nil)
        #expect(acc2.entityId != nil)
        #expect(cat.entityId != nil)
        #expect(acc1.balance == 500_000)
        #expect(transferTx.amount == 100_000)
        #expect(transferTx.workspaceId == ws.id)
        #expect(transferTx.accountId == acc1.entityId)
        #expect(transferTx.transferTargetAccountId == acc2.entityId)
        #expect(transferTx.transferTargetAccountName == "Bank")
        #expect(shift.workspaceId == ws.id)
    }

    @Test func updateBillRefreshesAccountAndCategoryUUIDsSoOldRenameCannotOverwrite() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let oldAcc = FinanceAccount(name: "Cash", kind: "Cash", balance: 1_000_000, workspaceId: ws.id)
        let newAcc = FinanceAccount(name: "BCA", kind: "Bank", balance: 2_000_000, workspaceId: ws.id)
        let oldCat = FinanceCategory(name: "Utilities", icon: "bolt.fill", budget: 500_000, workspaceId: ws.id)
        let newCat = FinanceCategory(name: "Subscriptions", icon: "tv", budget: 500_000, workspaceId: ws.id)
        let bill = FinanceBill(
            title: "Fiber",
            amount: 300_000,
            dueDate: .now,
            frequency: "Monthly",
            categoryName: "Utilities",
            accountName: "Cash",
            workspaceId: ws.id,
            accountId: oldAcc.entityId,
            categoryId: oldCat.entityId
        )

        context.insert(ws)
        context.insert(oldAcc)
        context.insert(newAcc)
        context.insert(oldCat)
        context.insert(newCat)
        context.insert(bill)
        try context.save()

        ledger.updateBill(
            bill,
            title: "Fiber",
            amount: 350_000,
            dueDate: .now,
            frequency: "Monthly",
            categoryName: "Subscriptions",
            accountName: "BCA"
        )

        #expect(bill.accountId == newAcc.entityId)
        #expect(bill.categoryId == newCat.entityId)

        ledger.cascadeAccountRename(accountId: oldAcc.entityId, from: "Cash", to: "Wallet", workspaceId: ws.id)
        ledger.cascadeCategoryRename(categoryId: oldCat.entityId, from: "Utilities", to: "Bills", workspaceId: ws.id)

        #expect(bill.accountName == "BCA")
        #expect(bill.categoryName == "Subscriptions")
    }

    @Test func updateCurrencySyncsPreferencesOnlyForDefaultOrActiveWorkspace() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ledger = makeLedger(context)

        let wsDefault = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let wsTravel = FinanceWorkspace(name: "Travel", colorName: "blue", currencyCode: "JPY")
        let prefs = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")
        context.insert(wsDefault)
        context.insert(wsTravel)
        context.insert(prefs)
        try context.save()

        ledger.updateCurrency(for: wsTravel, to: "EUR", activeWorkspaceId: wsDefault.id)
        #expect(wsTravel.currencyCode == "EUR")
        #expect(prefs.currencyCode == "IDR")

        ledger.updateCurrency(for: wsTravel, to: "USD", activeWorkspaceId: wsTravel.id)
        #expect(wsTravel.currencyCode == "USD")
        #expect(prefs.currencyCode == "USD")

        ledger.updateCurrency(for: wsDefault, to: "SGD", activeWorkspaceId: wsTravel.id)
        #expect(wsDefault.currencyCode == "SGD")
        #expect(prefs.currencyCode == "SGD")
    }
}
