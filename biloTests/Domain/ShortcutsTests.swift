import Testing
@testable import bilo
import Foundation
import AppIntents
import SwiftData

@MainActor
struct ShortcutsTests {
    @Test func logTransactionIntentIsConfiguredToOpenApp() {
        #expect(LogTransactionIntent.openAppWhenRun)
        #expect(String(localized: LogTransactionIntent.title) == "Log Transaction")
    }

    @Test func createExpenseFromNotificationIntentRunsInBackground() {
        #expect(!CreateExpenseFromNotificationIntent.openAppWhenRun)
        #expect(String(localized: CreateExpenseFromNotificationIntent.title) == "Create Expense from Notification")
    }

    @Test func performingIntentUpdatesAppState() async throws {
        let appState = AppState.shared
        appState.showingAddTransaction = false

        let intent = LogTransactionIntent()
        _ = try await intent.perform()

        #expect(appState.showingAddTransaction)
        appState.showingAddTransaction = false
    }

    @Test func biloAppShortcutsRegistersBothShortcuts() {
        let shortcuts = BiloShortcuts.appShortcuts
        #expect(shortcuts.count == 2)
    }

    @Test func notificationParserFiltersOutNonTransactions() {
        #expect(NotificationTransactionParser.parse("Hey, are we still meeting for lunch today?") == nil)
        #expect(NotificationTransactionParser.parse("Kode OTP transaksi transfer Rp 500.000 Anda adalah 482910. Jangan berikan kepada siapapun.") == nil)
        #expect(NotificationTransactionParser.parse("Promo spesial! Pembayaran QRIS cashback s/d Rp 50.000 di seluruh merchant.") == nil)
        #expect(NotificationTransactionParser.parse("Harga barang ini Rp 120.000 saja") == nil)
    }

    @Test func notificationParserParsesMyBCAAndStandardNotifications() {
        let myBcaSpent = NotificationTransactionParser.parse("You spent IDR 33,000.00 at Miscellaneous.")
        #expect(myBcaSpent != nil)
        #expect(myBcaSpent?.amount == 33_000)
        #expect(myBcaSpent?.type == "Expense")
        #expect(myBcaSpent?.merchantName == "Miscellaneous")

        let myBcaReceived = NotificationTransactionParser.parse("You received IDR 22,800.00 at Miscellaneous category.")
        #expect(myBcaReceived != nil)
        #expect(myBcaReceived?.amount == 22_800)
        #expect(myBcaReceived?.type == "Income")
        #expect(myBcaReceived?.merchantName == "Miscellaneous")

        let nameless = NotificationTransactionParser.parse("Transaksi QRIS sebesar Rp 45.000 berhasil.")
        #expect(nameless != nil)
        #expect(nameless?.amount == 45_000)
        #expect(nameless?.type == "Expense")
        #expect(nameless?.merchantName == "")

        let named = NotificationTransactionParser.parse("Pembayaran QRIS Rp 32.500 di Kopi Kenangan berhasil pada 07/11 14:20.")
        #expect(named != nil)
        #expect(named?.amount == 32_500)
        #expect(named?.type == "Expense")
        #expect(named?.merchantName == "Kopi Kenangan")

        let english = NotificationTransactionParser.parse("You paid $15.50 to Starbucks via Debit Card.")
        #expect(english != nil)
        #expect(english?.amount == 15.50)
        #expect(english?.type == "Expense")
        #expect(english?.merchantName == "Starbucks")
    }

    @Test func notificationParserParsesIndonesianMyBCANotifications() {
        let incomeTransfer = NotificationTransactionParser.parse(
            "Pemasukan sebesar IDR 100,000.00 dari YULI**US TAND***LO di kategori Transfer Rekening."
        )
        #expect(incomeTransfer != nil)
        #expect(incomeTransfer?.amount == 100_000)
        #expect(incomeTransfer?.type == "Income")

        let expenseLainnya = NotificationTransactionParser.parse(
            "Pengeluaran sebesar IDR 58,162.00 di kategori Lainnya."
        )
        #expect(expenseLainnya != nil)
        #expect(expenseLainnya?.amount == 58_162)
        #expect(expenseLainnya?.type == "Expense")

        let expensePembayaran = NotificationTransactionParser.parse(
            "Pengeluaran sebesar IDR 26,000.00 di kategori Pembayaran."
        )
        #expect(expensePembayaran != nil)
        #expect(expensePembayaran?.amount == 26_000)
        #expect(expensePembayaran?.type == "Expense")
    }

    @Test func shortcutAlwaysCreatesDraftAndReviewConfirmsOneByOne() async throws {
        let store = DraftExpenseStore.shared
        store.clearAll()

        let promoIntent = CreateExpenseFromNotificationIntent(
            notificationBody: "Promo Diskon Rp 25.000 untuk pembayaran hari ini!"
        )
        _ = try await promoIntent.perform()
        #expect(store.drafts.isEmpty)

        let spentIntent = CreateExpenseFromNotificationIntent(
            notificationBody: "You spent IDR 33,000.00 at Miscellaneous."
        )
        _ = try await spentIntent.perform()
        #expect(store.drafts.count == 1)
        #expect(store.drafts.first?.amount == 33_000)
        #expect(store.drafts.first?.type == "Expense")
        #expect(store.drafts.first?.title == "Miscellaneous")

        let receivedIntent = CreateExpenseFromNotificationIntent(
            notificationBody: "You received IDR 22,800.00 at Miscellaneous category."
        )
        _ = try await receivedIntent.perform()
        #expect(store.drafts.count == 2)
        #expect(store.drafts[1].amount == 22_800)
        #expect(store.drafts[1].type == "Income")
        #expect(store.drafts[1].title == "Miscellaneous")

        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: FinanceCategory.self,
            FinanceAccount.self,
            FinancePreferences.self,
            FinanceTransaction.self,
            FinanceBill.self,
            FinanceWorkspace.self,
            configurations: config
        )
        let context = container.mainContext
        let account = FinanceAccount(name: "BCA", kind: "Savings", balance: 200_000)
        context.insert(account)
        try context.save()

        let initialTransactions = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(initialTransactions.isEmpty)
        #expect(account.balance == 200_000)

        let firstDraft = store.drafts[0]
        let confirmedTx1 = store.confirmDraft(
            firstDraft,
            title: firstDraft.title,
            categoryName: "Food & dining",
            accountName: "BCA",
            workspaceId: nil,
            in: context
        )
        #expect(confirmedTx1.title == "Miscellaneous")
        #expect(confirmedTx1.type == "Expense")
        #expect(confirmedTx1.amount == 33_000)
        #expect(account.balance == 167_000)
        #expect(store.drafts.count == 1)

        let secondDraft = store.drafts[0]
        let confirmedTx2 = store.confirmDraft(
            secondDraft,
            title: secondDraft.title,
            categoryName: "Salary",
            accountName: "BCA",
            workspaceId: nil,
            in: context
        )
        #expect(confirmedTx2.title == "Miscellaneous")
        #expect(confirmedTx2.type == "Income")
        #expect(confirmedTx2.amount == 22_800)
        #expect(account.balance == 189_800)
        #expect(store.drafts.isEmpty)

        store.clearAll()
    }

    @Test func categoryMatchingFollowsPriorityAndTieBreaking() {
        let categories = ["Food & dining", "Transport", "Bills & Utilities", "Miscellaneous", "Fast food", "TV"]

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: [nil, "Jago - Transport", "Food", "You spent IDR 25,000 at Food."],
                availableCategories: categories
            ) == "Transport"
        )

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: ["", "myBCA", "Miscellaneous", "You spent IDR 33,000.00 at Miscellaneous."],
                availableCategories: categories
            ) == "Miscellaneous"
        )

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: ["", nil, "Food", "You spent IDR 33,000.00 at Food."],
                availableCategories: categories
            ) == "Food & dining"
        )

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: ["", nil, "", "You paid IDR 50,000 for electricity & water."],
                availableCategories: categories
            ) == nil
        )

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: ["", nil, "", "You paid IDR 100,000 for TV subscription."],
                availableCategories: categories
            ) == "TV"
        )

        #expect(
            NotificationTransactionParser.matchCategory(
                signals: ["", nil, "", "You paid IDR 100,000 for activity pass."],
                availableCategories: categories
            ) == nil
        )
    }

    @Test func intentCapturesNotificationSourceForAccountAndCategoryMatching() async throws {
        let store = DraftExpenseStore.shared
        store.clearAll()

        let intent = CreateExpenseFromNotificationIntent(
            notificationBody: "You spent IDR 45,000.00 at Warung Makan.",
            notificationSource: "Jago - Food"
        )
        _ = try await intent.perform()

        let draft = try #require(store.drafts.first)
        #expect(draft.accountName == "Jago")
        #expect(draft.notificationSource == "Jago - Food")
        #expect(draft.notificationBody == "You spent IDR 45,000.00 at Warung Makan.")
        #expect(
            draft.resolvedCategoryName(expenseCategories: ["Food & dining", "Transport"]) == "Food & dining"
        )

        store.clearAll()
    }

    @Test func incomeDraftResolvesAgainstIncomeCategories() {
        let draft = DraftExpense(
            title: "Freelance",
            amount: 2_500_000,
            type: "Income",
            notificationSource: "BCA",
            notificationBody: "You received IDR 2,500,000 from Freelance project."
        )

        #expect(draft.resolvedCategoryName(expenseCategories: ["Food & dining"]) == "Freelance")
    }

    @Test func legacyDraftJsonDecodesWithoutNotificationSourceOrBody() throws {
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "title": "Miscellaneous",
          "amount": 33000,
          "type": "Expense",
          "accountName": "BCA",
          "categoryName": "",
          "date": 0
        }
        """
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode(DraftExpense.self, from: data)
        #expect(decoded.title == "Miscellaneous")
        #expect(decoded.notificationSource == nil)
        #expect(decoded.notificationBody == nil)
        #expect(decoded.resolvedCategoryName(expenseCategories: ["Food & dining", "Miscellaneous"]) == "Miscellaneous")
    }
}
