import Foundation
import SwiftData

struct WorkspaceManager {
    static let activeWorkspaceKey = "activeWorkspaceId"
    static let availableCurrencies = [
        "IDR", "USD", "EUR", "JPY", "GBP", "SGD", "AUD", "CAD", "CHF", "CNY", "KRW", "MYR", "THB"
    ]

    @discardableResult
    static func ensureDefaultWorkspace(in context: ModelContext, fallbackCurrency: String = "IDR") -> FinanceWorkspace {
        let descriptor = FetchDescriptor<FinanceWorkspace>(sortBy: [SortDescriptor(\.createdAt, order: .forward)])
        let workspaces = (try? context.fetch(descriptor)) ?? []

        let prefDescriptor = FetchDescriptor<FinancePreferences>()
        let resolvedCurrency = (try? context.fetch(prefDescriptor))?.first?.currencyCode ?? fallbackCurrency

        let defaultWorkspace: FinanceWorkspace
        if let existingDefault = workspaces.first(where: { $0.isDefault }) {
            defaultWorkspace = existingDefault
        } else if let first = workspaces.first {
            first.isDefault = true
            first.name = FinanceWorkspace.defaultName
            defaultWorkspace = first
            try? context.save()
        } else {
            let newDefault = FinanceWorkspace.makeDefault(currencyCode: resolvedCurrency)
            context.insert(newDefault)
            try? context.save()
            defaultWorkspace = newDefault
        }

        // Backfill any legacy data with nil workspaceId to the default workspace
        backfillLegacyData(to: defaultWorkspace.id, in: context)

        return defaultWorkspace
    }

    private static func backfillLegacyData(to defaultWorkspaceId: UUID, in context: ModelContext) {
        FinanceLedger.backfillLegacyData(to: defaultWorkspaceId, in: context)
    }

    @MainActor
    static func deleteWorkspace(_ workspace: FinanceWorkspace, in context: ModelContext) {
        FinanceLedger(modelContext: context).deleteWorkspace(workspace)
    }

    static func resolveActiveWorkspace(from workspaces: [FinanceWorkspace], activeIdString: String) -> FinanceWorkspace? {
        if let uuid = UUID(uuidString: activeIdString),
           let matched = workspaces.first(where: { $0.id == uuid }) {
            return matched
        }
        return workspaces.first(where: { $0.isDefault }) ?? workspaces.first
    }

    static func resolveWorkspace(
        id: UUID?,
        from workspaces: [FinanceWorkspace],
        activeIdString: String
    ) -> FinanceWorkspace? {
        if let id, let matched = workspaces.first(where: { $0.id == id }) {
            return matched
        }
        return resolveActiveWorkspace(from: workspaces, activeIdString: activeIdString)
    }

    static func resolvedCurrency(workspace: FinanceWorkspace?, preferences: FinancePreferences?) -> String {
        workspace?.currencyCode ?? preferences?.currencyCode ?? "IDR"
    }

    static func resolvedCycleRule(workspace: FinanceWorkspace?, preferences: FinancePreferences?) -> CycleRule {
        let fallbackStartDay = preferences?.cycleStartDay ?? 1
        return workspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
}

protocol WorkspaceScoped {
    var workspaceId: UUID? { get }
}

extension FinanceTransaction: WorkspaceScoped {}
extension FinanceCategory: WorkspaceScoped {}
extension FinanceAccount: WorkspaceScoped {}
extension FinanceBill: WorkspaceScoped {}
extension FinanceExpenseSplit: WorkspaceScoped {}
extension BudgetShift: WorkspaceScoped {}

extension Sequence where Element: WorkspaceScoped {
    func scoped(to workspace: FinanceWorkspace?) -> [Element] {
        guard let workspace else { return Array(self) }
        return filter { workspace.matches(workspaceId: $0.workspaceId) }
    }
}
