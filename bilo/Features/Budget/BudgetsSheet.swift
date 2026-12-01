import SwiftUI
import SwiftData

struct BudgetsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var categories: [FinanceCategory]
    @Query private var transactions: [FinanceTransaction]
    @Query private var bills: [FinanceBill]
    @Query private var budgetShifts: [BudgetShift]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    var workspaceId: UUID? = nil

    private var targetWorkspace: FinanceWorkspace? {
        if let workspaceId {
            return workspaces.first { $0.id == workspaceId }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var snapshot: WorkspaceSnapshot {
        WorkspaceSnapshot.build(
            workspace: targetWorkspace,
            preferences: preferences.first,
            transactions: transactions,
            categories: categories,
            bills: bills,
            shifts: budgetShifts
        )
    }

    private var scopedCategories: [FinanceCategory] { snapshot.categories }
    private var cycleRule: CycleRule { snapshot.cycleRule }
    private var currencyCode: String { snapshot.currencyCode }
    private var cycleStart: Date { snapshot.cycleStart }
    private var nextCycle: Date { snapshot.nextCycle }
    private var spentByCategory: [String: Int] { snapshot.spendingSummary.spentByCategory }
    private var totalBudget: Int { snapshot.totalBudget }
    private var totalSpent: Int { snapshot.spendingSummary.totalExpenses }
    private var remainingBudget: Int { max(totalBudget - totalSpent, 0) }
    private var overBudgetCount: Int { snapshot.overBudgetCount }
    private var upcomingBills: Int { snapshot.upcomingBillsInCycle }
    private var budgetHealth: BudgetHealth { snapshot.budgetHealth }

    private func effectiveBudget(for category: FinanceCategory) -> Int {
        snapshot.effectiveBudget(for: category)
    }

    private func netShift(for category: FinanceCategory) -> Int {
        snapshot.netShift(for: category.name)
    }

    private var paceStatusColor: Color { budgetHealth.color }

    private var paceBadgeTitle: String {
        switch budgetHealth {
        case .overBudget:
            return "Over budget"
        case .atLimit:
            return "Budget reached"
        case .categoryOver:
            return "\(overBudgetCount) over budget"
        case .healthy:
            return "Within budget"
        }
    }

    private var paceBadgeIcon: String {
        switch budgetHealth {
        case .overBudget:
            return "exclamationmark.circle.fill"
        case .atLimit:
            return "minus.circle.fill"
        case .categoryOver:
            return "exclamationmark.triangle.fill"
        case .healthy:
            return "checkmark.circle.fill"
        }
    }

    private func formattedBalance(_ amount: Int) -> String {
        MoneyFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func categoryColor(_ category: FinanceCategory) -> Color {
        CategoryStyle.color(named: category.colorName, categoryName: category.name)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    cycleSummaryCard

                    categoriesSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.system)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
    }

    private var cycleSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule))
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if totalBudget > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: paceBadgeIcon)
                            .font(.system(size: 11, weight: .semibold))
                        Text(paceBadgeTitle)
                            .font(.cabin(size: 12, weight: .medium))
                    }
                    .foregroundStyle(paceStatusColor)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(formattedBalance(totalSpent))
                    .font(.cabin(size: 30, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                Text("of \(formattedBalance(totalBudget)) total planned")
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
            }

            if totalBudget > 0 {
                let summaryProgress = FinanceMath.progressFraction(totalSpent, of: totalBudget)
                LinearProgressBar(
                    progress: summaryProgress,
                    tint: paceStatusColor,
                    height: 6,
                    trackOpacity: 0.40
                )
                .animation(.biloData, value: summaryProgress)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Remaining")
                            .font(.cabin(size: 11, weight: .bold))
                            .foregroundStyle(Palette.muted)
                        Text(formattedBalance(remainingBudget))
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(paceStatusColor)
                            .contentTransition(.numericText())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("Usage")
                            .font(.cabin(size: 11, weight: .bold))
                            .foregroundStyle(Palette.muted)
                        Text("\(Int(round(Double(totalSpent) / Double(max(totalBudget, 1)) * 100)))%")
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(paceStatusColor)
                            .contentTransition(.numericText())
                    }
                }
                .padding(.top, 2)
            } else {
                Text("Set category budgets in Settings to track monthly limits.")
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .padding(.vertical, 4)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 22)
    }

    private var categoriesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Categories")
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                let budgetedCount = scopedCategories.filter { $0.budget > 0 || effectiveBudget(for: $0) > 0 }.count
                if budgetedCount > 0 {
                    Text("\(budgetedCount) of \(scopedCategories.count) budgeted")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
            .padding(.horizontal, 2)

            if scopedCategories.isEmpty {
                EmptyStateCard(icon: "tag", message: "No categories yet")
            } else {
                let map = spentByCategory
                VStack(spacing: 11) {
                    ForEach(scopedCategories) { category in
                        categoryRow(category: category, spent: map[category.name] ?? 0)
                    }
                }
            }
        }
    }

    private func categoryRow(category: FinanceCategory, spent: Int) -> some View {
        let effective = effectiveBudget(for: category)
        let adjustment = netShift(for: category)
        let hasBudget = category.budget > 0 || effective > 0
        let targetBudget = effective > 0 ? effective : category.budget
        let progress = hasBudget && targetBudget > 0 ? CGFloat(spent) / CGFloat(targetBudget) : 0
        let isUncoveredOver = hasBudget && spent > effective
        let isCoveredOver = hasBudget && !isUncoveredOver && category.budget > 0 && spent > category.budget
        let isOver = isUncoveredOver || isCoveredOver
        let overTint = isUncoveredOver ? Palette.coral : Palette.yellow
        let tint = categoryColor(category)

        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.24), tint.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
                        )
                        .frame(width: 36, height: 36)

                    Image(systemName: category.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(category.name)
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)

                        if adjustment != 0 {
                            let isIncoming = adjustment > 0
                            let sign = isIncoming ? "+" : "-"
                            let compact = MoneyFormatter.formatCompactCurrency(abs(adjustment), code: currencyCode)
                            HStack(spacing: 2) {
                                Image(systemName: isIncoming ? "arrow.down.left" : "arrow.up.right")
                                    .font(.system(size: 9, weight: .bold))
                                Text("\(sign)\(compact)")
                                    .font(.cabin(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(isIncoming ? Palette.accent : Palette.muted)
                        }
                    }

                    if hasBudget {
                        Text("\(formattedBalance(spent)) of \(formattedBalance(targetBudget))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    } else {
                        Text("Spent \(formattedBalance(spent))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                Spacer()

                if hasBudget {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(Int(round(progress * 100)))%")
                            .font(.cabin(size: 14, weight: .bold))
                            .foregroundStyle(isOver ? overTint : Palette.ink)
                        if isOver {
                            Text("Over")
                                .font(.cabin(size: 10, weight: .bold))
                                .foregroundStyle(overTint)
                        }
                    }
                } else {
                    Text("No budget")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }

            if hasBudget {
                LinearProgressBar(
                    progress: progress,
                    tint: isOver ? overTint : tint,
                    height: 5,
                    trackOpacity: 0.35
                )
                .animation(.biloData, value: progress)
                .padding(.leading, 48)
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }
}
