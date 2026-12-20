import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct ExpenseSplitTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = FinanceSchema.schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func equalSplitDividesEvenlyIncludingMe() {
        let alice = SplitParticipant(name: "Alice")
        let bob = SplitParticipant(name: "Bob")
        let result = ExpenseSplitCalculator.calculateEqualCustom(
            total: 300_000,
            includeMe: true,
            myPinnedAmount: nil,
            participants: [alice, bob]
        )

        #expect(!result.isOverAllocated)
        #expect(Int(result.myShare.rounded()) == 100_000)
        #expect(Int(result.participants[0].computedAmount.rounded()) == 100_000)
        #expect(Int(result.participants[1].computedAmount.rounded()) == 100_000)
        #expect(Int(result.totalOthersShare.rounded()) == 200_000)
    }

    @Test func equalSplitExcludingMeSetsMyShareToZero() {
        let alice = SplitParticipant(name: "Alice")
        let bob = SplitParticipant(name: "Bob")
        let result = ExpenseSplitCalculator.calculateEqualCustom(
            total: 200_000,
            includeMe: false,
            myPinnedAmount: nil,
            participants: [alice, bob]
        )

        #expect(Int(result.myShare.rounded()) == 0)
        #expect(Int(result.participants[0].computedAmount.rounded()) == 100_000)
        #expect(Int(result.participants[1].computedAmount.rounded()) == 100_000)
    }

    @Test func customPinnedParticipantSplitsRemainderEquallyAmongOthers() {
        let alice = SplitParticipant(name: "Alice", isPinned: true, pinnedAmount: 40_000)
        let bob = SplitParticipant(name: "Bob")
        let result = ExpenseSplitCalculator.calculateEqualCustom(
            total: 300_000,
            includeMe: true,
            myPinnedAmount: nil,
            participants: [alice, bob]
        )

        #expect(!result.isOverAllocated)
        #expect(Int(result.participants[0].computedAmount.rounded()) == 40_000)
        #expect(Int(result.myShare.rounded()) == 130_000)
        #expect(Int(result.participants[1].computedAmount.rounded()) == 130_000)
    }

    @Test func pinnedOverAllocationFlagsError() {
        let alice = SplitParticipant(name: "Alice", isPinned: true, pinnedAmount: 250_000)
        let bob = SplitParticipant(name: "Bob", isPinned: true, pinnedAmount: 100_000)
        let result = ExpenseSplitCalculator.calculateEqualCustom(
            total: 300_000,
            includeMe: true,
            myPinnedAmount: nil,
            participants: [alice, bob]
        )

        #expect(result.isOverAllocated)
        #expect(Int(result.overflowAmount.rounded()) == 50_000)
    }

    @Test func itemizedSplitHandlesSharedItemsAndProportionalTax() {
        let alice = SplitParticipant(name: "Alice")
        let bob = SplitParticipant(name: "Bob")

        let items = [
            SplitLineItem(name: "Ramen", price: 50_000, assignedToMe: true, assigneeIds: []),
            SplitLineItem(name: "Curry", price: 60_000, assignedToMe: false, assigneeIds: [alice.id]),
            SplitLineItem(name: "Udon", price: 50_000, assignedToMe: false, assigneeIds: [bob.id]),
            SplitLineItem(name: "Gyoza", price: 40_000, assignedToMe: true, assigneeIds: [alice.id])
        ]

        let result = ExpenseSplitCalculator.calculateItemized(
            items: items,
            participants: [alice, bob],
            taxMode: .percent,
            taxValue: 10,
            serviceMode: .percent,
            serviceValue: 0,
            discountMode: .fixed,
            discountValue: 0
        )

        #expect(result.unassignedItemCount == 0)
        #expect(Int(result.itemsSubtotal.rounded()) == 200_000)
        #expect(Int(result.taxAmount.rounded()) == 20_000)
        #expect(Int(result.totalAmount.rounded()) == 220_000)
        #expect(Int(result.myShare.rounded()) == 77_000)
        #expect(Int(result.participants[0].computedAmount.rounded()) == 88_000)
        #expect(Int(result.participants[1].computedAmount.rounded()) == 55_000)
    }

    @Test func splitTransactionAndRepaymentAccountingIntegrity() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let bca = FinanceAccount(name: "BCA", kind: "Bank", balance: 1_000_000)
        let gopay = FinanceAccount(name: "GoPay", kind: "E-Wallet", balance: 100_000)
        context.insert(bca)
        context.insert(gopay)

        let tx = FinanceTransaction(
            title: "Sushi Dinner",
            amount: 300_000,
            type: "Expense",
            accountName: "BCA",
            categoryName: "Food & dining"
        )
        context.insert(tx)
        FinanceLedger.applyBalanceChange(for: tx, accounts: [bca, gopay], in: context)

        let draft = ExpenseSplitDraft(
            mode: .equalCustom,
            includeMe: true,
            participants: [SplitParticipant(name: "Alice"), SplitParticipant(name: "Bob")]
        )
        let ledger = FinanceLedger(modelContext: context)
        let split = try #require(ledger.upsertSplit(draft: draft, for: tx))

        #expect(bca.balance == 700_000)
        #expect(Int(tx.effectivePersonalAmount.rounded()) == 100_000)
        #expect(Int(split.totalOwedToMe.rounded()) == 200_000)

        let aliceId = split.participants[0].id
        ledger.recordSplitRepayment(
            split: split,
            participantId: aliceId,
            amount: 60_000,
            receivingAccountName: "GoPay",
            accounts: [bca, gopay]
        )

        #expect(gopay.balance == 160_000)
        #expect(Int(split.totalOwedToMe.rounded()) == 140_000)
        #expect(!split.participants[0].isSettled)

        let allTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let reimbursement = try #require(allTxs.first { $0.isReimbursement })
        #expect(!reimbursement.isRegularIncome)
        #expect(!reimbursement.isRegularExpense)
        #expect(Int(reimbursement.amount.rounded()) == 60_000)
        #expect(reimbursement.accountId == gopay.entityId)

        ledger.recordPersonRepayment(
            personName: "Alice",
            splits: [split],
            amount: 40_000,
            receivingAccountName: "BCA",
            accounts: [bca, gopay]
        )

        #expect(bca.balance == 740_000)
        #expect(split.participants[0].isSettled)
        #expect(Int(split.totalOwedToMe.rounded()) == 100_000)
    }

    @Test func breakdownFormatterProducesReadableSummary() {
        let alice = SplitParticipant(name: "Alice")
        let draft = ExpenseSplitDraft(
            mode: .itemized,
            includeMe: true,
            participants: [alice],
            items: [
                SplitLineItem(name: "Coffee", price: 40_000, assignedToMe: true, assigneeIds: []),
                SplitLineItem(name: "Matcha", price: 50_000, assignedToMe: false, assigneeIds: [alice.id])
            ],
            taxMode: .percent,
            taxValue: 10
        )

        let text = ExpenseSplitCalculator.formatBreakdownText(
            title: "Cafe Hangout",
            date: Date(timeIntervalSince1970: 1_700_000_000),
            currencyCode: "IDR",
            draft: draft,
            transactionTotal: 99_000
        )

        #expect(text.contains("Cafe Hangout"))
        #expect(text.contains("Coffee"))
        #expect(text.contains("Matcha"))
        #expect(text.contains("Tax (10%)"))
        #expect(text.contains("Alice"))
    }

    @Test func recordSelectedSplitRepaymentsAllocatesOldestFirstAndRemovesDraft() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let bca = FinanceAccount(name: "BCA", kind: "Bank", balance: 500_000)
        context.insert(bca)

        let olderDate = Date(timeIntervalSince1970: 1_700_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_700_100_000)
        let aliceOlder = SplitParticipant(name: "Alice", computedAmount: 60_000)
        let aliceNewer = SplitParticipant(name: "Alice", computedAmount: 50_000)
        let bobNewer = SplitParticipant(name: "Bob", computedAmount: 40_000)

        let olderSplit = FinanceExpenseSplit(
            transactionTitle: "Coffee",
            totalAmount: 120_000,
            myShare: 60_000,
            date: olderDate,
            accountName: "BCA",
            categoryName: "Food & dining",
            participants: [aliceOlder]
        )
        let newerSplit = FinanceExpenseSplit(
            transactionTitle: "Lunch",
            totalAmount: 150_000,
            myShare: 60_000,
            date: newerDate,
            accountName: "BCA",
            categoryName: "Food & dining",
            participants: [aliceNewer, bobNewer]
        )
        context.insert(olderSplit)
        context.insert(newerSplit)

        let draftId = UUID()
        var removedDraftIds: [UUID] = []
        let ledger = FinanceLedger(
            modelContext: context,
            onRemoveDraft: { removedDraftIds.append($0) }
        )

        let selections: Set<SplitRepaymentSelection> = [
            SplitRepaymentSelection(splitId: olderSplit.id, participantId: aliceOlder.id),
            SplitRepaymentSelection(splitId: newerSplit.id, participantId: aliceNewer.id)
        ]

        ledger.recordSelectedSplitRepayments(
            selections: selections,
            splits: [newerSplit, olderSplit],
            amount: 80_000,
            receivingAccountName: "BCA",
            date: newerDate,
            accounts: [bca],
            draftId: draftId
        )

        #expect(bca.balance == 580_000)
        #expect(removedDraftIds == [draftId])
        #expect(olderSplit.participants[0].isSettled)
        #expect(Int(olderSplit.participants[0].paidAmount.rounded()) == 60_000)
        #expect(Int(newerSplit.participants[0].paidAmount.rounded()) == 20_000)
        #expect(!newerSplit.participants[0].isSettled)
        #expect(Int(newerSplit.participants[1].paidAmount.rounded()) == 0)
        #expect(olderSplit.repayments.count == 1)
        #expect(newerSplit.repayments.count == 1)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let tx = try #require(txs.first)
        #expect(tx.isReimbursement)
        #expect(!tx.isRegularIncome)
        #expect(tx.title == "Repayment from Alice")
        #expect(tx.splitId == olderSplit.id)
        #expect(Int(tx.amount.rounded()) == 80_000)
    }

    @Test func recordSelectedSplitRepaymentsKeepsFullAmountOnOverpaymentAndFormatsMultipleNames() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let gopay = FinanceAccount(name: "GoPay", kind: "E-Wallet", balance: 100_000)
        context.insert(gopay)

        let alice = SplitParticipant(name: "Alice", computedAmount: 50_000)
        let bob = SplitParticipant(name: "Bob", computedAmount: 30_000)
        let split = FinanceExpenseSplit(
            transactionTitle: "Dinner",
            totalAmount: 120_000,
            myShare: 40_000,
            accountName: "GoPay",
            categoryName: "Food & dining",
            participants: [alice, bob]
        )
        context.insert(split)

        let ledger = FinanceLedger(modelContext: context)
        let selections: Set<SplitRepaymentSelection> = [
            SplitRepaymentSelection(splitId: split.id, participantId: alice.id),
            SplitRepaymentSelection(splitId: split.id, participantId: bob.id)
        ]

        ledger.recordSelectedSplitRepayments(
            selections: selections,
            splits: [split],
            amount: 100_000,
            receivingAccountName: "GoPay",
            accounts: [gopay]
        )

        #expect(gopay.balance == 200_000)
        #expect(split.isFullySettled)
        #expect(Int(split.totalRepaid.rounded()) == 80_000)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(txs.count == 1)
        let tx = try #require(txs.first)
        #expect(tx.isReimbursement)
        #expect(tx.title == "Repayment from Alice, Bob")
        #expect(Int(tx.amount.rounded()) == 100_000)
    }

    @Test func repaymentTitleFormatsDeduplicatedAndMultipleNames() {
        #expect(FinanceLedger.repaymentTitle(for: []) == "Repayment")
        #expect(FinanceLedger.repaymentTitle(for: ["Alice", "alice"]) == "Repayment from Alice")
        #expect(FinanceLedger.repaymentTitle(for: ["Alice", "Bob"]) == "Repayment from Alice, Bob")
        #expect(FinanceLedger.repaymentTitle(for: ["Alice", "Bob", "Cara"]) == "Repayment from Alice + 2 others")
    }
}
