import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct ExpenseSplitTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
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

        // Me: 50k ramen + half of 40k gyoza (20k) = 70k subtotal
        // Alice: 60k curry + half of 40k gyoza (20k) = 80k subtotal
        // Bob: 50k udon = 50k subtotal
        // Items subtotal = 200k; 10% tax = 20k; Grand total = 220k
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

        // Pay 300k from BCA, split equally among Me, Alice, Bob (100k each)
        let tx = FinanceTransaction(
            title: "Sushi Dinner",
            amount: 300_000,
            type: "Expense",
            accountName: "BCA",
            categoryName: "Food & dining"
        )
        context.insert(tx)
        FinanceSyncCoordinator.applyBalanceChange(for: tx, accounts: [bca, gopay], in: context)

        let draft = ExpenseSplitDraft(
            mode: .equalCustom,
            includeMe: true,
            participants: [SplitParticipant(name: "Alice"), SplitParticipant(name: "Bob")]
        )
        let split = try #require(ExpenseSplitService.upsertSplit(draft: draft, for: tx, in: context))

        // Account drops by full 300k, personal budget share is 100k, owed to me is 200k
        #expect(bca.balance == 700_000)
        #expect(Int(tx.effectivePersonalAmount.rounded()) == 100_000)
        #expect(Int(split.totalOwedToMe.rounded()) == 200_000)

        // Alice pays partial 60k to GoPay
        let aliceId = split.participants[0].id
        ExpenseSplitService.recordRepayment(
            split: split,
            participantId: aliceId,
            amount: 60_000,
            receivingAccountName: "GoPay",
            accounts: [bca, gopay],
            in: context
        )

        #expect(gopay.balance == 160_000)
        #expect(Int(split.totalOwedToMe.rounded()) == 140_000)
        #expect(!split.participants[0].isSettled)

        // Verify Reimbursement transaction is not counted as regular income or expense
        let allTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let reimbursement = try #require(allTxs.first { $0.isReimbursement })
        #expect(!reimbursement.isRegularIncome)
        #expect(!reimbursement.isRegularExpense)
        #expect(Int(reimbursement.amount.rounded()) == 60_000)

        // Alice settles remaining 40k via person repayment into BCA
        ExpenseSplitService.recordPersonRepayment(
            personName: "Alice",
            splits: [split],
            amount: 40_000,
            receivingAccountName: "BCA",
            accounts: [bca, gopay],
            in: context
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
}
