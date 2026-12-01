import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct FinanceBackupServiceTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = FinanceSchema.schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "bilo.tests.backup.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (defaults, suiteName)
    }

    @Test func exportAndReplaceRestoreRoundTripsAllEntitiesAndPreferences() throws {
        let sourceContainer = try makeContainer()
        let sourceContext = sourceContainer.mainContext
        let (sourceDefaults, sourceSuite) = try makeDefaults()
        defer { sourceDefaults.removePersistentDomain(forName: sourceSuite) }

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: sourceContext)
        defaultWs.cycleStartDay = 25
        defaultWs.cycleWeekendRule = .previousWeekday
        defaultWs.cycleOverrides = ["2026-11": "2026-11-24"]

        let japanWs = FinanceWorkspace(name: "Japan Trip", icon: "airplane", colorName: "rose", currencyCode: "JPY", isDefault: false)
        sourceContext.insert(japanWs)

        sourceContext.insert(FinancePreferences(cycleStartDay: 25, currencyCode: "IDR"))
        sourceDefaults.set(14, forKey: UpcomingBillsWindow.storageKey)
        sourceDefaults.set(japanWs.id.uuidString, forKey: WorkspaceManager.activeWorkspaceKey)

        let bank = FinanceAccount(name: "BCA", kind: "Bank", balance: 8_400_000, colorName: "blue", workspaceId: defaultWs.id)
        let card = FinanceAccount(name: "BCA Card", kind: "Credit", balance: -1_250_000, colorName: "amber", workspaceId: defaultWs.id, creditLimit: 15_000_000, statementDay: 20, dueDay: 5)
        sourceContext.insert(bank)
        sourceContext.insert(card)

        let food = FinanceCategory(name: "Food & dining", icon: "fork.knife", budget: 2_500_000, colorName: "coral", workspaceId: defaultWs.id, trackInSafeToSpend: true)
        sourceContext.insert(food)

        let bill = FinanceBill(title: "Internet", amount: 450_000, dueDate: Date(timeIntervalSince1970: 1_796_000_000), frequency: "Monthly", categoryName: "Bills & Utilities", accountName: "BCA", workspaceId: defaultWs.id, accountId: bank.ensureEntityId(), categoryId: food.ensureEntityId())
        sourceContext.insert(bill)

        let participant = SplitParticipant(name: "Budi", computedAmount: 75_000, paidAmount: 25_000)
        let split = FinanceExpenseSplit(
            transactionTitle: "Dinner",
            totalAmount: 150_000,
            myShare: 75_000,
            accountName: "BCA",
            categoryName: "Food & dining",
            workspaceId: defaultWs.id,
            participants: [participant]
        )
        sourceContext.insert(split)

        let shift = BudgetShift(fromCategoryName: "Shopping", toCategoryName: "Food & dining", amount: 200_000, cycleStartDate: Date(timeIntervalSince1970: 1_795_000_000), workspaceId: defaultWs.id)
        sourceContext.insert(shift)

        let tx1 = FinanceTransaction(title: "Dinner", amount: 150_000, type: "Expense", accountName: "BCA", categoryName: "Food & dining", date: Date(timeIntervalSince1970: 1_796_100_000), workspaceId: defaultWs.id, splitId: split.id, personalAmount: 75_000, accountId: bank.ensureEntityId(), categoryId: food.ensureEntityId())
        let tx2 = FinanceTransaction(title: "Ramen", amount: 1_200, type: "Expense", accountName: "Suica", categoryName: "Food", date: Date(timeIntervalSince1970: 1_796_200_000), workspaceId: japanWs.id)
        sourceContext.insert(tx1)
        sourceContext.insert(tx2)
        try sourceContext.save()

        let data = try FinanceBackupService.exportBackupData(from: sourceContext, userDefaults: sourceDefaults)
        let decoded = try FinanceBackupService.decodeBackup(from: data)
        let preview = FinanceBackupService.previewBackup(decoded, sampleLimit: 3)

        #expect(preview.workspacesCount == 2)
        #expect(preview.accountsCount == 2)
        #expect(preview.categoriesCount == 1)
        #expect(preview.billsCount == 1)
        #expect(preview.transactionsCount == 2)
        #expect(preview.splitsCount == 1)
        #expect(preview.budgetShiftsCount == 1)
        #expect(preview.sampleTransactions.first?.title == "Ramen")

        let destContainer = try makeContainer()
        let destContext = destContainer.mainContext
        let (destDefaults, destSuite) = try makeDefaults()
        defer { destDefaults.removePersistentDomain(forName: destSuite) }

        destContext.insert(FinanceAccount(name: "Stale Account", kind: "Cash", balance: 999))
        try destContext.save()

        let summary = FinanceBackupService.restoreBackup(
            decoded,
            mode: .replace,
            into: destContext,
            userDefaults: destDefaults,
            onCommit: { ctx in try? ctx.save() }
        )

        #expect(summary.mode == .replace)
        #expect(summary.accountsCount == 2)
        #expect(summary.billsCount == 1)
        #expect(summary.splitsCount == 1)
        #expect(summary.budgetShiftsCount == 1)
        #expect(summary.transactionsCount == 2)

        let restoredAccounts = try destContext.fetch(FetchDescriptor<FinanceAccount>())
        #expect(restoredAccounts.count == 2)
        #expect(restoredAccounts.contains(where: { $0.name == "Stale Account" }) == false)
        let restoredCard = try #require(restoredAccounts.first(where: { $0.name == "BCA Card" }))
        #expect(restoredCard.balance == -1_250_000)
        #expect(restoredCard.creditLimit == 15_000_000)
        #expect(restoredCard.statementDay == 20)
        #expect(restoredCard.dueDay == 5)

        let restoredWorkspaces = try destContext.fetch(FetchDescriptor<FinanceWorkspace>())
        let restoredDefault = try #require(restoredWorkspaces.first(where: { $0.isDefault }))
        #expect(restoredDefault.cycleStartDay == 25)
        #expect(restoredDefault.cycleWeekendRule == .previousWeekday)
        #expect(restoredDefault.cycleOverrides["2026-11"] == "2026-11-24")

        let restoredCategories = try destContext.fetch(FetchDescriptor<FinanceCategory>())
        #expect(restoredCategories.first?.trackInSafeToSpend == true)
        #expect(restoredCategories.first?.budget == 2_500_000)

        let restoredSplits = try destContext.fetch(FetchDescriptor<FinanceExpenseSplit>())
        #expect(restoredSplits.first?.participants.first?.name == "Budi")
        #expect(restoredSplits.first?.participants.first?.paidAmount == 25_000)

        #expect(destDefaults.integer(forKey: UpcomingBillsWindow.storageKey) == 14)
        #expect(destDefaults.string(forKey: WorkspaceManager.activeWorkspaceKey) == japanWs.id.uuidString)
    }

    @Test func mergeRestoreKeepsExistingDataSkipsDuplicatesAndAddsMissingItems() throws {
        let sourceContainer = try makeContainer()
        let sourceContext = sourceContainer.mainContext
        let sourceWs = WorkspaceManager.ensureDefaultWorkspace(in: sourceContext)

        let sharedDate = Date(timeIntervalSince1970: 1_796_300_000)
        let newDate = Date(timeIntervalSince1970: 1_796_400_000)

        let bca = FinanceAccount(name: "BCA", kind: "Bank", balance: 5_000_000, workspaceId: sourceWs.id)
        let gopay = FinanceAccount(name: "GoPay", kind: "E-wallet", balance: 300_000, workspaceId: sourceWs.id)
        sourceContext.insert(bca)
        sourceContext.insert(gopay)

        let txExisting = FinanceTransaction(title: "Coffee", amount: 30_000, type: "Expense", accountName: "BCA", categoryName: "Food", date: sharedDate, workspaceId: sourceWs.id)
        let txNew = FinanceTransaction(title: "Lunch", amount: 50_000, type: "Expense", accountName: "BCA", categoryName: "Food", date: newDate, workspaceId: sourceWs.id)
        sourceContext.insert(txExisting)
        sourceContext.insert(txNew)
        try sourceContext.save()

        let data = try FinanceBackupService.exportBackupData(from: sourceContext)
        let decoded = try FinanceBackupService.decodeBackup(from: data)

        let destContainer = try makeContainer()
        let destContext = destContainer.mainContext
        let destWs = WorkspaceManager.ensureDefaultWorkspace(in: destContext)
        let existingBCA = FinanceAccount(name: "BCA", kind: "Bank", balance: 1_000_000, workspaceId: destWs.id)
        destContext.insert(existingBCA)
        destContext.insert(FinanceTransaction(title: "Coffee", amount: 30_000, type: "Expense", accountName: "BCA", categoryName: "Food", date: sharedDate, workspaceId: destWs.id))
        try destContext.save()

        let impact = FinanceBackupService.analyzeImpact(decoded, against: destContext)
        #expect(impact.current.accounts == 1)
        #expect(impact.incoming.accounts == 2)
        #expect(impact.mergeAdditions.accounts == 1)
        #expect(impact.mergeAdditions.transactions == 1)
        #expect(impact.mergeSkippedTransactions == 1)

        let summary = FinanceBackupService.restoreBackup(
            decoded,
            mode: .merge,
            into: destContext,
            onCommit: { ctx in try? ctx.save() }
        )

        #expect(summary.mode == .merge)
        #expect(summary.accountsCount == 1)
        #expect(summary.transactionsCount == 1)
        #expect(summary.skippedTransactionsCount == 1)

        let destAccounts = try destContext.fetch(FetchDescriptor<FinanceAccount>())
        #expect(destAccounts.count == 2)
        let mergedBCA = try #require(destAccounts.first(where: { $0.name == "BCA" }))
        let addedGoPay = try #require(destAccounts.first(where: { $0.name == "GoPay" }))
        #expect(mergedBCA.balance == 950_000)
        #expect(addedGoPay.balance == 300_000)

        let destTxs = try destContext.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(destTxs.count == 2)
    }
}
