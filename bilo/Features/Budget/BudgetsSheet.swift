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

    private var scopedCategories: [FinanceCategory] {
        categories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedTransactions: [FinanceTransaction] {
        transactions.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedBills: [FinanceBill] {
        bills.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        targetWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: .now, rule: cycleRule)
    }

    private var nextCycle: Date {
        FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule)
    }

    private var cycleExpenses: [FinanceTransaction] {
        let start = cycleStart
        let end = nextCycle
        return scopedTransactions.filter {
            $0.isRegularExpense && $0.date >= start && $0.date < end
        }
    }

    private var spentByCategory: [String: Int] {
        Dictionary(grouping: cycleExpenses, by: \.categoryName)
            .mapValues { Int($0.reduce(0.0) { $0 + $1.effectivePersonalAmount }.rounded()) }
    }

    private var totalBudget: Int {
        scopedCategories.reduce(0) { $0 + $1.budget }
    }

    private var totalSpent: Int {
        Int(cycleExpenses.reduce(0.0) { $0 + $1.effectivePersonalAmount }.rounded())
    }

    private var remainingBudget: Int {
        max(totalBudget - totalSpent, 0)
    }

    private var overBudgetCount: Int {
        let map = spentByCategory
        return scopedCategories.filter { category in
            let effective = effectiveBudget(for: category)
            return effective > 0 && (map[category.name] ?? 0) > effective
        }.count
    }

    private func effectiveBudget(for category: FinanceCategory) -> Int {
        BudgetShiftCalculator.effectiveBudget(
            for: category,
            shifts: budgetShifts,
            cycleStartDate: cycleStart,
            cycleEndDate: nextCycle,
            calendar: Calendar.current
        )
    }

    private func netShift(for category: FinanceCategory) -> Int {
        BudgetShiftCalculator.netAdjustment(
            for: category.name,
            shifts: budgetShifts,
            cycleStartDate: cycleStart,
            cycleEndDate: nextCycle,
            calendar: Calendar.current
        )
    }

    private var upcomingBills: Int {
        BudgetCycleCard.upcomingBillsTotal(bills: scopedBills, relativeTo: .now, cycleEnd: nextCycle)
    }

    private var budgetHealth: BudgetCycleCard.BudgetHealth {
        BudgetCycleCard.BudgetHealth.evaluate(
            spent: totalSpent,
            upcomingBills: upcomingBills,
            budgetLimit: totalBudget,
            overBudgetCategoryCount: overBudgetCount
        )
    }

    private var paceStatusColor: Color {
        guard totalBudget > 0 else { return Palette.green }
        return budgetHealth.color
    }

    private var paceBadgeTitle: String {
        switch budgetHealth {
        case .overBudget:
            return "Over budget"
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
        case .categoryOver:
            return "exclamationmark.triangle.fill"
        case .healthy:
            return "checkmark.circle.fill"
        }
    }

    private func formattedBalance(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func categoryColor(_ category: FinanceCategory) -> Color {
        CategoryStyle.color(named: category.colorName, categoryName: category.name)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    // Cycle Summary Card
                    cycleSummaryCard

                    // Unified Categories List
                    categoriesSection
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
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
                GeometryReader { proxy in
                    let progress = min(CGFloat(totalSpent) / CGFloat(max(totalBudget, 1)), 1.0)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.line.opacity(0.40))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [paceStatusColor, paceStatusColor.opacity(0.72)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(proxy.size.width * progress, 0))
                    }
                    .animation(.biloData, value: progress)
                }
                .frame(height: 6)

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
        let isOver = hasBudget && targetBudget > 0 && spent > targetBudget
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
                    Text(category.name)
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    if hasBudget {
                        HStack(spacing: 4) {
                            Text("\(formattedBalance(spent)) of \(formattedBalance(targetBudget))")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)

                            if adjustment > 0 {
                                Text("· +\(TodayWidgetFormatter.formatCompactCurrency(adjustment, code: currencyCode)) borrowed")
                                    .font(.cabin(size: 11, weight: .semibold))
                                    .foregroundStyle(Palette.accent)
                            } else if adjustment < 0 {
                                Text("· -\(TodayWidgetFormatter.formatCompactCurrency(abs(adjustment), code: currencyCode)) lent")
                                    .font(.cabin(size: 11, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                        }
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
                            .foregroundStyle(isOver ? Palette.coral : Palette.ink)
                        if isOver {
                            Text("Over")
                                .font(.cabin(size: 10, weight: .bold))
                                .foregroundStyle(Palette.coral)
                        }
                    }
                } else {
                    Text("No budget")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }

            if hasBudget {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.line.opacity(0.35))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: isOver ? [Palette.coral, Palette.coral.opacity(0.75)] : [tint, tint.opacity(0.70)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(proxy.size.width * min(progress, 1.0), 0))
                    }
                    .animation(.biloData, value: progress)
                }
                .frame(height: 5)
                .padding(.leading, 48)
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }
}
