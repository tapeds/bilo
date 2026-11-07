import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct TransactionCSVServiceTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func exportIncludesAllWorkspacesAndEscapesSpecialCharacters() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)
        let tripWs = FinanceWorkspace(name: "Japan, 2026", currencyCode: "JPY")
        context.insert(tripWs)

        let date1 = ISO8601DateFormatter().date(from: "2026-11-01T10:30:00Z")!
        let date2 = ISO8601DateFormatter().date(from: "2026-11-02T14:00:00Z")!
        let date3 = ISO8601DateFormatter().date(from: "2026-11-03T09:15:00Z")!

        let tx1 = FinanceTransaction(
            title: "Coffee, \"Artisan\"",
            amount: 45_000,
            type: "Expense",
            accountName: "BCA",
            categoryName: "Food & dining",
            date: date1,
            isRecurring: true,
            workspaceId: defaultWs.id
        )
        let tx2 = FinanceTransaction(
            title: "Transfer: BCA ➔ Gopay",
            amount: 200_000,
            type: "Transfer",
            accountName: "BCA",
            categoryName: "Transfer",
            date: date2,
            workspaceId: defaultWs.id
        )
        let tx3 = FinanceTransaction(
            title: "Ramen",
            amount: 1_200,
            type: "Expense",
            accountName: "Suica",
            categoryName: "Food",
            date: date3,
            workspaceId: tripWs.id
        )

        context.insert(tx1)
        context.insert(tx2)
        context.insert(tx3)
        try context.save()

        let csv = TransactionCSVService.exportCSV(from: context)
        let rows = TransactionCSVService.parseCSVRows(csv)

        #expect(rows.count == 4)
        #expect(rows[0] == TransactionCSVService.headers)
        #expect(rows[1][1] == "Coffee, \"Artisan\"")
        #expect(rows[1][2] == "45000")
        #expect(rows[1][7] == "true")
        #expect(rows[1][8] == "Default")

        #expect(rows[2][3] == "Transfer")
        #expect(rows[2][4] == "BCA")
        #expect(rows[2][5] == "Gopay")

        #expect(rows[3][1] == "Ramen")
        #expect(rows[3][8] == "Japan, 2026")
    }

    @Test func roundTripImportAutoCreatesEntitiesAndAppliesBalancesAndSkipsDuplicates() throws {
        let sourceContainer = try makeContainer()
        let sourceContext = sourceContainer.mainContext

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: sourceContext)
        let tripWs = FinanceWorkspace(name: "Trip", currencyCode: "JPY")
        sourceContext.insert(tripWs)

        let date1 = ISO8601DateFormatter().date(from: "2026-11-01T08:00:00Z")!
        let date2 = ISO8601DateFormatter().date(from: "2026-11-02T08:00:00Z")!
        let date3 = ISO8601DateFormatter().date(from: "2026-11-03T08:00:00Z")!
        let date4 = ISO8601DateFormatter().date(from: "2026-11-04T08:00:00Z")!

        sourceContext.insert(FinanceTransaction(
            title: "Monthly Salary",
            amount: 10_000_000,
            type: "Income",
            accountName: "BCA",
            categoryName: "Salary",
            date: date1,
            workspaceId: defaultWs.id
        ))
        sourceContext.insert(FinanceTransaction(
            title: "Groceries",
            amount: 500_000,
            type: "Expense",
            accountName: "BCA",
            categoryName: "Daily Needs",
            date: date2,
            workspaceId: defaultWs.id
        ))
        sourceContext.insert(FinanceTransaction(
            title: "Transfer: BCA ➔ Wallet",
            amount: 1_000_000,
            type: "Transfer",
            accountName: "BCA",
            categoryName: "Transfer",
            date: date3,
            workspaceId: defaultWs.id
        ))
        sourceContext.insert(FinanceTransaction(
            title: "Train Ticket",
            amount: 3_000,
            type: "Expense",
            accountName: "Suica",
            categoryName: "Transit",
            date: date4,
            workspaceId: tripWs.id
        ))
        try sourceContext.save()

        let exportedCSV = TransactionCSVService.exportCSV(from: sourceContext)

        // Import into a brand new container
        let destContainer = try makeContainer()
        let destContext = destContainer.mainContext

        let firstImport = TransactionCSVService.importCSV(exportedCSV, into: destContext)
        #expect(firstImport.importedCount == 4)
        #expect(firstImport.skippedCount == 0)
        #expect(firstImport.createdWorkspacesCount == 1) // "Trip" created, "Default" ensured
        #expect(firstImport.createdAccountsCount == 3) // BCA, Wallet, Suica
        #expect(firstImport.createdCategoriesCount == 2) // Daily Needs, Transit

        let destWorkspaces = try destContext.fetch(FetchDescriptor<FinanceWorkspace>())
        let destDefaultWs = try #require(destWorkspaces.first(where: { $0.isDefault }))
        let destTripWs = try #require(destWorkspaces.first(where: { $0.name == "Trip" }))

        let destAccounts = try destContext.fetch(FetchDescriptor<FinanceAccount>())
        let bca = try #require(destAccounts.first(where: { $0.name == "BCA" && $0.workspaceId == destDefaultWs.id }))
        let wallet = try #require(destAccounts.first(where: { $0.name == "Wallet" && $0.workspaceId == destDefaultWs.id }))
        let suica = try #require(destAccounts.first(where: { $0.name == "Suica" && $0.workspaceId == destTripWs.id }))

        // BCA: +10,000,000 - 500,000 - 1,000,000 = 8,500,000
        #expect(bca.balance == 8_500_000)
        // Wallet: +1,000,000
        #expect(wallet.balance == 1_000_000)
        // Suica: -3,000
        #expect(suica.balance == -3_000)

        // Re-importing the exact same CSV should skip all 4 duplicates and leave balances unchanged
        let secondImport = TransactionCSVService.importCSV(exportedCSV, into: destContext)
        #expect(secondImport.importedCount == 0)
        #expect(secondImport.skippedCount == 4)
        #expect(bca.balance == 8_500_000)
        #expect(wallet.balance == 1_000_000)
        #expect(suica.balance == -3_000)
    }

    @Test func importHandlesSpreadsheetFormattedDatesAndInvalidRows() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let csv = """
        date,title,amount,type,account,to_account,category,is_recurring,workspace
        2026-11-05,Lunch,75000,Expense,Cash,,Food & dining,false,Default
        2026-11-06,,150000,Transfer,Cash,Savings,,false,Default
        invalid-date,Bad Row,10000,Expense,Cash,,Food,false,Default
        2026-11-07,Zero Amount,0,Expense,Cash,,Food,false,Default
        """

        let summary = TransactionCSVService.importCSV(csv, into: context)
        #expect(summary.importedCount == 2)
        #expect(summary.skippedCount == 2)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date)]))
        #expect(txs.count == 2)
        #expect(txs[0].title == "Lunch")
        #expect(txs[1].title == "Transfer: Cash ➔ Savings")
        #expect(txs[1].categoryName == "Transfer")
    }
}
