import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct WorkspaceTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func defaultWorkspaceIsCreatedWhenNoneExists() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let workspace = WorkspaceManager.ensureDefaultWorkspace(in: context, fallbackCurrency: "IDR")

        #expect(workspace.name == "Default")
        #expect(workspace.isDefault)
        #expect(workspace.icon == "square.grid.2x2.fill")
        #expect(workspace.colorName == "mint")
        #expect(workspace.currencyCode == "IDR")

        let fetched = try context.fetch(FetchDescriptor<FinanceWorkspace>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.id == workspace.id)
    }

    @Test func legacyDataIsBackfilledToDefaultWorkspace() throws {
        let container = try makeContainer()
        let context = container.mainContext

        // Insert legacy entities with nil workspaceId
        let cat = FinanceCategory(name: "Food", icon: "fork.knife", budget: 100_000)
        let acc = FinanceAccount(name: "Cash", kind: "Cash", balance: 50_000)
        let tx = FinanceTransaction(title: "Lunch", amount: 20_000, type: "Expense", accountName: "Cash", categoryName: "Food")
        let bill = FinanceBill(title: "Wifi", amount: 300_000)

        context.insert(cat)
        context.insert(acc)
        context.insert(tx)
        context.insert(bill)
        try context.save()

        #expect(cat.workspaceId == nil)
        #expect(acc.workspaceId == nil)
        #expect(tx.workspaceId == nil)
        #expect(bill.workspaceId == nil)

        // Ensure default workspace
        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)

        #expect(cat.workspaceId == defaultWs.id)
        #expect(acc.workspaceId == defaultWs.id)
        #expect(tx.workspaceId == defaultWs.id)
        #expect(bill.workspaceId == defaultWs.id)
    }

    @Test func workspaceMatchingLogicHandlesNilAndCustomIds() {
        let defaultWs = FinanceWorkspace.makeDefault()
        let customWs = FinanceWorkspace(name: "Japan trip", icon: "airplane", colorName: "rose", currencyCode: "JPY")

        // Default workspace matches its own id and nil legacy ids
        #expect(defaultWs.matches(workspaceId: defaultWs.id))
        #expect(defaultWs.matches(workspaceId: nil))
        #expect(!defaultWs.matches(workspaceId: customWs.id))

        // Custom workspace matches only its own id
        #expect(customWs.matches(workspaceId: customWs.id))
        #expect(!customWs.matches(workspaceId: nil))
        #expect(!customWs.matches(workspaceId: defaultWs.id))
    }

    @Test func cannotDeleteDefaultWorkspace() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)
        WorkspaceManager.deleteWorkspace(defaultWs, in: context)

        let fetched = try context.fetch(FetchDescriptor<FinanceWorkspace>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.isDefault == true)
    }

    @Test func deletingCustomWorkspaceCascadesItsEntities() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)

        let tripWs = FinanceWorkspace(name: "Japan", icon: "airplane", colorName: "rose", currencyCode: "JPY")
        context.insert(tripWs)

        let tripCat = FinanceCategory(name: "Ramen", icon: "cup.and.saucer.fill", workspaceId: tripWs.id)
        let tripAcc = FinanceAccount(name: "Suica", kind: "E-wallet", balance: 5000, workspaceId: tripWs.id)
        let tripTx = FinanceTransaction(title: "Dinner", amount: 1200, type: "Expense", accountName: "Suica", categoryName: "Ramen", workspaceId: tripWs.id)
        let tripBill = FinanceBill(title: "JR Pass", amount: 30000, workspaceId: tripWs.id)

        let defCat = FinanceCategory(name: "Groceries", icon: "bag.fill", workspaceId: defaultWs.id)
        let defTx = FinanceTransaction(title: "Supermarket", amount: 50000, type: "Expense", accountName: "Wallet", categoryName: "Groceries", workspaceId: defaultWs.id)

        context.insert(tripCat)
        context.insert(tripAcc)
        context.insert(tripTx)
        context.insert(tripBill)
        context.insert(defCat)
        context.insert(defTx)
        try context.save()

        WorkspaceManager.deleteWorkspace(tripWs, in: context)

        let remainingWorkspaces = try context.fetch(FetchDescriptor<FinanceWorkspace>())
        #expect(remainingWorkspaces.count == 1)
        #expect(remainingWorkspaces.first?.id == defaultWs.id)

        let remainingCats = try context.fetch(FetchDescriptor<FinanceCategory>())
        #expect(remainingCats.count == 1)
        #expect(remainingCats.first?.name == "Groceries")

        let remainingAccs = try context.fetch(FetchDescriptor<FinanceAccount>())
        #expect(remainingAccs.isEmpty)

        let remainingTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(remainingTxs.count == 1)
        #expect(remainingTxs.first?.title == "Supermarket")

        let remainingBills = try context.fetch(FetchDescriptor<FinanceBill>())
        #expect(remainingBills.isEmpty)
    }

    @Test func customWorkspaceStoresItsOwnCurrency() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let workspace = FinanceWorkspace(name: "Europe Vacation", icon: "airplane", colorName: "sky", currencyCode: "EUR")
        context.insert(workspace)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<FinanceWorkspace>())
        let euroWs = fetched.first { $0.name == "Europe Vacation" }
        #expect(euroWs?.currencyCode == "EUR")
    }

    @Test func defaultWorkspaceInheritsCurrencyFromPreferencesIfAvailable() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let pref = FinancePreferences(cycleStartDay: 5, currencyCode: "GBP")
        context.insert(pref)
        try context.save()

        let workspace = WorkspaceManager.ensureDefaultWorkspace(in: context)
        #expect(workspace.currencyCode == "GBP")
    }

    @Test func resolveActiveWorkspaceSelectsCorrectWorkspaceOrFallsBack() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context, fallbackCurrency: "USD")
        let tripWs = FinanceWorkspace(name: "Trip", icon: "airplane", colorName: "sky", currencyCode: "JPY")
        context.insert(tripWs)
        try context.save()

        let allWorkspaces = try context.fetch(FetchDescriptor<FinanceWorkspace>())

        // Matching custom workspace id
        let resolvedTrip = WorkspaceManager.resolveActiveWorkspace(from: allWorkspaces, activeIdString: tripWs.id.uuidString)
        #expect(resolvedTrip?.id == tripWs.id)
        #expect(resolvedTrip?.currencyCode == "JPY")

        // Matching default workspace id
        let resolvedDefault = WorkspaceManager.resolveActiveWorkspace(from: allWorkspaces, activeIdString: defaultWs.id.uuidString)
        #expect(resolvedDefault?.id == defaultWs.id)
        #expect(resolvedDefault?.currencyCode == "USD")

        // Invalid or empty id falls back to default
        let resolvedFallback = WorkspaceManager.resolveActiveWorkspace(from: allWorkspaces, activeIdString: "invalid-uuid")
        #expect(resolvedFallback?.id == defaultWs.id)
    }
}
