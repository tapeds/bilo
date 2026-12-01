import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct TransactionFormModelTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(schema: FinanceSchema.schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: FinanceSchema.schema, configurations: [config])
    }

    @Test func installmentFeeAndMonthlyOverrideSyncCleanly() {
        var form = TransactionFormModel()
        form.amountText = "1200000"
        form.installmentMonths = 6

        form.updateInstallmentFee("120000")
        let feeTotals = form.resolvedInstallmentTotals(isCreditAccount: true)
        #expect(feeTotals.total == 1_320_000)
        #expect(feeTotals.monthly == 220_000)
        #expect(feeTotals.fee == 120_000)

        form.updateInstallmentMonthlyOverride("250000")
        let monthlyTotals = form.resolvedInstallmentTotals(isCreditAccount: true)
        #expect(monthlyTotals.total == 1_500_000)
        #expect(monthlyTotals.monthly == 250_000)
        #expect(monthlyTotals.fee == 300_000)
        #expect(form.installmentFeeText == "300000")

        let draft = form.makeTransactionDraft(isCreditAccount: true, workspaceId: nil)
        #expect(draft?.amount == 1_500_000)
        #expect(draft?.installmentMonths == 6)
        #expect(draft?.installmentMonthlyAmount == 250_000)
        #expect(draft?.installmentFee == 300_000)
    }

    @Test func editingInstallmentTransactionPreservesPrincipalAndAllowsUpdatingPlan() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let credit = FinanceAccount(name: "BCA Card", kind: "Credit", balance: 0, workspaceId: ws.id, statementDay: 15, dueDay: 25)
        context.insert(ws)
        context.insert(credit)
        try context.save()

        let ledger = FinanceLedger(modelContext: context, onCommit: { try? $0.save() })
        let initialDraft = TransactionDraft(
            title: "Laptop",
            amount: 6_300_000,
            type: TransactionType.expense.rawValue,
            accountName: "BCA Card",
            categoryName: "Shopping",
            workspaceId: ws.id,
            installmentMonths: 6,
            installmentMonthlyAmount: 1_050_000,
            installmentFee: 300_000
        )
        let tx = ledger.recordTransaction(initialDraft)

        var form = TransactionFormModel(transaction: tx)
        #expect(form.principalAmountValue == 6_000_000)
        #expect(form.installmentMonths == 6)
        #expect(form.installmentFeeText == "300000")

        form.installmentMonths = 12
        form.updateInstallmentFee("600000")
        let updatedDraft = try #require(form.makeTransactionDraft(isCreditAccount: true, workspaceId: ws.id))
        ledger.updateTransaction(tx, with: updatedDraft)

        #expect(tx.amount == 6_600_000)
        #expect(tx.installmentMonths == 12)
        #expect(tx.installmentMonthlyAmount == 550_000)
        #expect(tx.installmentFee == 600_000)
    }

    @Test func transferAccountSelectionPreventsSameSourceAndTarget() {
        var form = TransactionFormModel()
        form.type = .transfer
        form.syncAccounts(availableNames: ["Cash", "Bank", "Wallet"])
        #expect(form.accountName == "Cash")
        #expect(form.targetAccountName == "Bank")

        form.selectAccount("Bank", availableNames: ["Cash", "Bank", "Wallet"])
        #expect(form.accountName == "Bank")
        #expect(form.targetAccountName == "Cash")

        form.amountText = "500000"
        let draft = form.makeTransactionDraft(isCreditAccount: false, workspaceId: nil)
        #expect(draft?.title == "Transfer: Bank ➔ Cash")
        #expect(draft?.categoryName == "Transfer")
        #expect(draft?.targetAccountName == "Cash")
    }

    @Test func syncAccountsPrefersLastUsedAccountWhenNoDraftHintExists() {
        var form = TransactionFormModel()
        form.syncAccounts(
            availableNames: ["BCA", "Cash", "GoPay"],
            fallbackHint: nil,
            preferredAccountName: "GoPay"
        )
        #expect(form.accountName == "GoPay")

        var draftForm = TransactionFormModel()
        draftForm.syncAccounts(
            availableNames: ["BCA", "Cash", "GoPay"],
            fallbackHint: "BCA",
            preferredAccountName: "GoPay"
        )
        #expect(draftForm.accountName == "BCA")
    }

    @Test func linkedBillFrequencyResolvesByBillIdEvenAfterBillRename() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let ws = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        let bank = FinanceAccount(name: "Bank", kind: "Bank", balance: 1_000_000, workspaceId: ws.id)
        context.insert(ws)
        context.insert(bank)
        try context.save()

        let ledger = FinanceLedger(modelContext: context, onCommit: { try? $0.save() })
        let tx = ledger.recordTransaction(
            TransactionDraft(
                title: "Netflix",
                amount: 186_000,
                type: TransactionType.expense.rawValue,
                accountName: "Bank",
                categoryName: "Subscriptions",
                workspaceId: ws.id
            ),
            recurringFrequency: RecurringFrequency.monthly.rawValue
        )

        let bills = try context.fetch(FetchDescriptor<FinanceBill>())
        let bill = try #require(bills.first)
        bill.title = "Netflix Family"
        bill.frequency = RecurringFrequency.yearly.rawValue
        try context.save()

        #expect(ledger.linkedBillFrequency(for: tx, workspace: ws) == .yearly)
    }

    @Test func overspendAllocationPlanAutoSplitsAndClamps() {
        var plan = OverspendAllocationPlan(
            deficitAmount: 500_000,
            currencyCode: "IDR",
            surplusByCategory: [
                ("Shopping", 300_000),
                ("Transport", 400_000),
                ("Fun", 200_000)
            ]
        )

        #expect(plan.contributions["Shopping"] == 300_000)
        #expect(plan.contributions["Transport"] == 200_000)
        #expect(plan.contributions["Fun"] == 0)
        #expect(plan.totalAllocated == 500_000)
        #expect(plan.remainingDeficit == 0)
        #expect(plan.isFullyCovered)
        #expect(plan.stepIncrement == 50_000)

        plan.adjustContribution(by: 500_000, for: "Shopping", maxSurplus: 300_000)
        #expect(plan.contributions["Shopping"] == 300_000)

        plan.adjustContribution(by: -400_000, for: "Shopping", maxSurplus: 300_000)
        #expect(plan.contributions["Shopping"] == 0)
        #expect(plan.remainingDeficit == 300_000)
        #expect(!plan.isFullyCovered)
    }

    @Test func draftPreselectsMatchedCategoryAndSourceAccountAndKeepsTitleEmpty() {
        let expenseDraft = DraftExpense(
            title: "Coffee",
            amount: 35_000,
            type: "Expense",
            accountName: "",
            notificationSource: "myBCA",
            notificationBody: "You spent IDR 35,000 at Coffee."
        )

        var expenseForm = TransactionFormModel(draft: expenseDraft)
        #expect(expenseForm.title.isEmpty)
        expenseForm.syncAccounts(availableNames: ["Cash", "BCA", "GoPay"], fallbackHint: expenseDraft.notificationSource)
        expenseForm.syncInitialCategory(
            availableExpenseCategoryNames: ["Food & dining", "Coffee", "Transport"],
            draft: expenseDraft
        )
        #expect(expenseForm.accountName == "BCA")
        #expect(expenseForm.categoryName == "Coffee")

        let incomeDraft = DraftExpense(
            title: "",
            amount: 5_000_000,
            type: "Income",
            notificationSource: "Gift",
            notificationBody: "You received IDR 5,000,000."
        )
        var incomeForm = TransactionFormModel(draft: incomeDraft)
        incomeForm.syncInitialCategory(
            availableExpenseCategoryNames: ["Food & dining"],
            draft: incomeDraft
        )
        #expect(incomeForm.categoryName == "Gift")

        let unmatchedDraft = DraftExpense(
            title: "Random Shop",
            amount: 20_000,
            type: "Expense",
            notificationBody: "You spent IDR 20,000 at Random Shop."
        )
        var unmatchedForm = TransactionFormModel(draft: unmatchedDraft)
        unmatchedForm.syncInitialCategory(
            availableExpenseCategoryNames: ["Transport", "Shopping"],
            draft: unmatchedDraft
        )
        #expect(unmatchedForm.categoryName == "Transport")
    }
}
