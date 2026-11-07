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

    @Test func performingIntentUpdatesAppStateAndPostsNotification() async throws {
        let appState = AppState.shared
        appState.showingAddTransaction = false

        var notificationReceived = false
        let observer = NotificationCenter.default.addObserver(
            forName: .openAddTransactionSheet,
            object: nil,
            queue: .main
        ) { _ in
            notificationReceived = true
        }

        let intent = LogTransactionIntent()
        _ = try await intent.perform()

        #expect(appState.showingAddTransaction)
        #expect(notificationReceived)

        NotificationCenter.default.removeObserver(observer)
        appState.showingAddTransaction = false
    }

    @Test func biloAppShortcutsRegistersBothShortcuts() {
        let shortcuts = BiloShortcuts.appShortcuts
        #expect(shortcuts.count == 2)
    }

    @Test func notificationParserFiltersOutNonTransactions() {
        // Plain chat or system notification without amount
        #expect(NotificationTransactionParser.parse("Hey, are we still meeting for lunch today?") == nil)
        // OTP / verification notification even if it mentions Rp or transfer
        #expect(NotificationTransactionParser.parse("Kode OTP transaksi transfer Rp 500.000 Anda adalah 482910. Jangan berikan kepada siapapun.") == nil)
        // Promo / marketing notification
        #expect(NotificationTransactionParser.parse("Promo spesial! Pembayaran QRIS cashback s/d Rp 50.000 di seluruh merchant.") == nil)
        // Amount without any transaction keyword
        #expect(NotificationTransactionParser.parse("Harga barang ini Rp 120.000 saja") == nil)
    }

    @Test func notificationParserExtractsNamelessAndNamedTransactions() {
        // Nameless transaction notification -> becomes draft with empty merchantName
        let nameless = NotificationTransactionParser.parse("Transaksi QRIS sebesar Rp 45.000 berhasil.")
        #expect(nameless != nil)
        #expect(nameless?.amount == 45_000)
        #expect(nameless?.merchantName == "")

        // Named transaction notification -> extracts merchant name and amount
        let named = NotificationTransactionParser.parse("Pembayaran QRIS Rp 32.500 di Kopi Kenangan berhasil pada 07/11 14:20.")
        #expect(named != nil)
        #expect(named?.amount == 32_500)
        #expect(named?.merchantName == "Kopi Kenangan")

        // English notification with USD
        let english = NotificationTransactionParser.parse("You paid $15.50 to Starbucks via Debit Card.")
        #expect(english != nil)
        #expect(english?.amount == 15.50)
        #expect(english?.merchantName == "Starbucks")
    }

    @Test func shortcutAlwaysCreatesDraftAndReviewConfirmsOneByOne() async throws {
        let store = DraftExpenseStore.shared
        store.clearAll()

        // 1. Non-transaction notification is rejected and not added to drafts
        let promoIntent = CreateExpenseFromNotificationIntent(
            notificationText: "Promo Diskon Rp 25.000 untuk pembayaran hari ini!"
        )
        _ = try await promoIntent.perform()
        #expect(store.drafts.isEmpty)

        // 2. Nameless transaction notification creates a draft with empty title
        let namelessIntent = CreateExpenseFromNotificationIntent(
            notificationText: "Transaksi debit BCA sebesar Rp 50.000 berhasil."
        )
        _ = try await namelessIntent.perform()
        #expect(store.drafts.count == 1)
        #expect(store.drafts.first?.amount == 50_000)
        #expect(store.drafts.first?.title == "")
        #expect(store.drafts.first?.accountName == "BCA")

        // 3. Named transaction notification also goes to drafts (not directly to Activity)
        let namedIntent = CreateExpenseFromNotificationIntent(
            notificationText: "Pembayaran QRIS sebesar Rp 28.000 ke Indomaret berhasil."
        )
        _ = try await namedIntent.perform()
        #expect(store.drafts.count == 2)
        #expect(store.drafts[1].amount == 28_000)
        #expect(store.drafts[1].title == "Indomaret")

        // 4. Verify drafts do NOT affect SwiftData transactions or account balances until confirmed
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

        // 5. Confirm first draft (leaving title blank -> defaults to selected Category name)
        let firstDraft = store.drafts[0]
        let confirmedTx1 = store.confirmDraft(
            firstDraft,
            title: firstDraft.title,
            categoryName: "Food & dining",
            accountName: "BCA",
            workspaceId: nil,
            in: context
        )
        #expect(confirmedTx1.title == "Food & dining")
        #expect(confirmedTx1.amount == 50_000)
        #expect(account.balance == 150_000)
        #expect(store.drafts.count == 1)

        // 6. Confirm second draft 1-by-1
        let secondDraft = store.drafts[0]
        let confirmedTx2 = store.confirmDraft(
            secondDraft,
            title: secondDraft.title,
            categoryName: "Shopping",
            accountName: "BCA",
            workspaceId: nil,
            in: context
        )
        #expect(confirmedTx2.title == "Indomaret")
        #expect(confirmedTx2.amount == 28_000)
        #expect(account.balance == 122_000)
        #expect(store.drafts.isEmpty)

        store.clearAll()
    }
}
