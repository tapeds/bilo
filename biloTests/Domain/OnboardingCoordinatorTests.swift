import Testing
@testable import bilo
import Foundation
import SwiftData

@MainActor
struct OnboardingCoordinatorTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = FinanceSchema.schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test func shouldShowOnboardingOnlyOnFreshNonUITestingLaunch() {
        #expect(OnboardingCoordinator.shouldShowOnboarding(hasCompletedFlag: false, hasExistingData: false, isUITesting: false) == true)
        #expect(OnboardingCoordinator.shouldShowOnboarding(hasCompletedFlag: true, hasExistingData: false, isUITesting: false) == false)
        #expect(OnboardingCoordinator.shouldShowOnboarding(hasCompletedFlag: false, hasExistingData: true, isUITesting: false) == false)
        #expect(OnboardingCoordinator.shouldShowOnboarding(hasCompletedFlag: false, hasExistingData: false, isUITesting: true) == false)
    }

    @Test func csvPreviewCountsValidFailedAndSampleRows() {
        let csv = """
        date,title,amount,type,account,to_account,category,is_recurring,workspace
        2026-11-01,Kopi,28000,Expense,GoPay,,Food & dining,false,Default
        2026-11-02,Grab,45000,Expense,GoPay,,Transport,false,Default
        bad-date,Broken,1000,Expense,Cash,,Others,false,Default
        2026-11-03,Salary,12000000,Income,BCA,,Salary,false,Default
        2026-11-04,Lunch,55000,Expense,GoPay,,Food & dining,false,Default
        2026-11-05,Zero,0,Expense,Cash,,Others,false,Default
        """

        let preview = TransactionCSVService.previewCSV(csv, sampleLimit: 3)
        #expect(preview.totalRowsParsed == 6)
        #expect(preview.validCount == 4)
        #expect(preview.failedCount == 2)
        #expect(preview.sampleRows.count == 3)
        #expect(preview.sampleRows[0].title == "Kopi")
        #expect(preview.sampleRows[1].title == "Grab")
        #expect(preview.sampleRows[2].title == "Salary")
    }

    @Test func commitSavesCurrencyPaydayCategoriesAndAccounts() throws {
        let container = try makeContainer()
        let context = container.mainContext

        var draft = OnboardingDraft()
        draft.currencyCode = "USD"
        draft.cycleStartDay = 25
        draft.categories = [
            OnboardingCategoryDraft(name: "Food & dining", icon: "fork.knife", colorName: "coral", budget: 600, isSelected: true),
            OnboardingCategoryDraft(name: "Rent", icon: "house.fill", colorName: "sky", budget: 1500, isSelected: false)
        ]
        draft.accounts = [
            OnboardingAccountDraft(name: "Checking", kind: "Bank", balance: 3000, colorName: "blue"),
            OnboardingAccountDraft(name: "Visa", kind: "Credit", balance: 250, colorName: "amber")
        ]

        var didCommit = false
        let ledger = FinanceLedger(
            modelContext: context,
            onCommit: { ctx in
                try? ctx.save()
                didCommit = true
            }
        )

        OnboardingCoordinator.commit(draft, in: context, ledger: ledger)

        #expect(didCommit == true)

        let workspaces = try context.fetch(FetchDescriptor<FinanceWorkspace>())
        let defaultWs = try #require(workspaces.first(where: { $0.isDefault }))
        #expect(defaultWs.currencyCode == "USD")
        #expect(defaultWs.cycleStartDay == 25)

        let prefs = try context.fetch(FetchDescriptor<FinancePreferences>())
        #expect(prefs.first?.currencyCode == "USD")
        #expect(prefs.first?.cycleStartDay == 25)

        let categories = try context.fetch(FetchDescriptor<FinanceCategory>())
        #expect(categories.count == 1)
        #expect(categories.first?.name == "Food & dining")
        #expect(categories.first?.budget == 600)

        let accounts = try context.fetch(FetchDescriptor<FinanceAccount>())
        #expect(accounts.count == 2)
        let checking = try #require(accounts.first(where: { $0.name == "Checking" }))
        let visa = try #require(accounts.first(where: { $0.name == "Visa" }))
        #expect(checking.balance == 3000)
        #expect(visa.balance == -250)
        #expect(visa.owedAmount == 250)
    }

    @Test func factoryResetClearsOnboardingCompletionFlag() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let suiteName = "bilo.tests.onboarding.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(true, forKey: OnboardingStorage.completedKey)
        let defaultWs = WorkspaceManager.ensureDefaultWorkspace(in: context)

        let engine = FinanceSyncEngine(
            widgetUpdater: { _ in },
            widgetResetter: { },
            draftClearer: { },
            userDefaults: defaults
        )

        engine.handleFactoryReset(defaultWorkspaceId: defaultWs.id, in: context)
        #expect(defaults.bool(forKey: OnboardingStorage.completedKey) == false)
    }
}
