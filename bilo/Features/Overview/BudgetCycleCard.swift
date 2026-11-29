import SwiftUI
import SwiftData

struct BudgetCycleCard: View {
    @Query private var categories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var transactions: [FinanceTransaction]
    @Query private var bills: [FinanceBill]
    @Query private var budgetShifts: [BudgetShift]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @State private var showingAdjustCycleSheet = false

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] {
        categories.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedTransactions: [FinanceTransaction] {
        transactions.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedBills: [FinanceBill] {
        bills.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        activeWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var budgetLimit: Int { scopedCategories.reduce(0) { $0 + $1.budget } }
    private var currentCycleMonth: CycleMonth { FinanceMonthCycle.cycleMonth(containing: .now, rule: cycleRule) }
    private var cycleStart: Date { FinanceMonthCycle.startDate(for: currentCycleMonth, rule: cycleRule) }
    private var nextCycle: Date { FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule) }
    private var cycleLength: Int {
        max(Calendar.current.dateComponents([.day], from: cycleStart, to: nextCycle).day ?? 30, 1)
    }
    private var elapsedDays: Int {
        let dayCount = Calendar.current.dateComponents([.day], from: cycleStart, to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return min(max(dayCount + 1, 1), cycleLength)
    }
    private var daysRemaining: Int { max(cycleLength - elapsedDays, 0) }
    private var cycleExpenses: [FinanceTransaction] {
        let start = cycleStart
        let end = nextCycle
        return scopedTransactions.filter {
            $0.isRegularExpense && $0.date >= start && $0.date < end
        }
    }
    private var spent: Int {
        Int(cycleExpenses.reduce(0.0) { $0 + $1.effectivePersonalAmount }.rounded())
    }
    private var upcomingBills: Int {
        Self.upcomingBillsTotal(bills: scopedBills, relativeTo: .now, cycleEnd: nextCycle)
    }
    private var committed: Int { spent + upcomingBills }
    private var freeRemaining: Int { budgetLimit - committed }
    private var isOverBudget: Bool { budgetLimit > 0 && freeRemaining < 0 }
    private var usedPercent: Int {
        guard budgetLimit > 0 else { return 0 }
        return Int(round(Double(committed) / Double(budgetLimit) * 100))
    }

    private var categoryBudgetStats: (active: Int, over: Int) {
        let calendar = Calendar.current
        let start = cycleStart
        let end = nextCycle
        let spentByCategory = Dictionary(grouping: cycleExpenses, by: \.categoryName)
            .mapValues { Int($0.reduce(0.0) { $0 + $1.effectivePersonalAmount }.rounded()) }
        var active = 0
        var over = 0
        for category in scopedCategories {
            let effective = BudgetShiftCalculator.effectiveBudget(
                for: category,
                shifts: budgetShifts,
                cycleStartDate: start,
                cycleEndDate: end,
                calendar: calendar
            )
            guard effective > 0 else { continue }
            active += 1
            if (spentByCategory[category.name] ?? 0) > effective {
                over += 1
            }
        }
        return (active, over)
    }

    private var activeBudgetCount: Int { categoryBudgetStats.active }
    private var overBudgetCount: Int { categoryBudgetStats.over }
    private var onBudgetCount: Int { max(activeBudgetCount - overBudgetCount, 0) }

    enum BudgetHealth: Equatable {
        case healthy       // green: total committed <= budget and no categories over 100%
        case categoryOver  // yellow: total committed <= budget, but 1+ categories exceeded 100%
        case overBudget    // coral: total committed (spent + upcoming bills) > budget

        var color: Color {
            switch self {
            case .healthy: return Palette.green
            case .categoryOver: return Palette.yellow
            case .overBudget: return Palette.coral
            }
        }

        static func evaluate(
            spent: Int,
            upcomingBills: Int,
            budgetLimit: Int,
            overBudgetCategoryCount: Int
        ) -> BudgetHealth {
            guard budgetLimit > 0 else { return .healthy }
            if spent + upcomingBills > budgetLimit {
                return .overBudget
            }
            if overBudgetCategoryCount > 0 {
                return .categoryOver
            }
            return .healthy
        }
    }

    /// Sums unpaid bill occurrences falling strictly after today and before the end of the current cycle.
    /// Bills due today or earlier are already synced into transactions by `BillSyncService`.
    static func upcomingBillsTotal(
        bills: [FinanceBill],
        relativeTo referenceDate: Date = .now,
        cycleEnd: Date,
        calendar: Calendar = .current
    ) -> Int {
        let today = calendar.startOfDay(for: referenceDate)
        let end = calendar.startOfDay(for: cycleEnd)
        guard end > today else { return 0 }

        var total = 0
        for bill in bills {
            var due = calendar.startOfDay(for: bill.dueDate)
            var guardCount = 0
            while due < end && guardCount < 16 {
                guardCount += 1
                if due > today {
                    total += bill.amount
                }
                let nextDue: Date?
                switch bill.frequency {
                case "Weekly":
                    nextDue = calendar.date(byAdding: .day, value: 7, to: due)
                case "Yearly":
                    nextDue = calendar.date(byAdding: .year, value: 1, to: due)
                default:
                    nextDue = calendar.date(byAdding: .month, value: 1, to: due)
                }
                guard let advanced = nextDue, advanced > due else { break }
                due = advanced
            }
        }
        return total
    }

    private var health: BudgetHealth {
        BudgetHealth.evaluate(
            spent: spent,
            upcomingBills: upcomingBills,
            budgetLimit: budgetLimit,
            overBudgetCategoryCount: overBudgetCount
        )
    }

    private var statusTitle: String {
        guard budgetLimit > 0 else { return "No budget set" }
        if isOverBudget {
            return "Over budget"
        }
        return upcomingBills > 0 ? "Left after bills" : "Left in budget"
    }

    private var statusColor: Color {
        guard budgetLimit > 0 else { return Palette.muted }
        return health.color
    }

    private var spentBarColor: Color {
        switch health {
        case .healthy: return Palette.green
        case .categoryOver: return Palette.yellow
        case .overBudget: return Palette.coral
        }
    }

    private var billsBarColor: Color {
        isOverBudget ? Palette.coral.opacity(0.45) : Palette.ink.opacity(0.32)
    }

    private var headerBadgeText: String {
        guard activeBudgetCount > 0 else { return "No budgets" }
        if overBudgetCount > 0 {
            return "\(overBudgetCount) over budget"
        }
        return "\(usedPercent)% used"
    }

    private var headerBadgeColor: Color {
        guard activeBudgetCount > 0 else { return Palette.muted }
        if overBudgetCount > 0 || isOverBudget {
            return health.color
        }
        return Palette.muted
    }

    private var onBudgetColor: Color {
        guard activeBudgetCount > 0 else { return Palette.muted }
        return overBudgetCount > 0 ? health.color : Palette.green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if activeWorkspace != nil {
                    Button {
                        showingAdjustCycleSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Text(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule))
                                .font(.cabin(size: 13, weight: .medium))
                                .foregroundStyle(Palette.muted)
                            if cycleRule.hasOverride(for: currentCycleMonth) {
                                Circle()
                                    .fill(Palette.system)
                                    .frame(width: 5, height: 5)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Adjust current cycle start date")
                    .accessibilityIdentifier("overview.adjustCycleButton")
                } else {
                    Text(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule))
                        .font(.cabin(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(headerBadgeText)
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(headerBadgeColor)
                    .contentTransition(.numericText())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle)
                    .font(.cabin(size: 17, weight: .semibold))
                    .foregroundStyle(statusColor)

                let heroAmount = budgetLimit > 0 ? abs(freeRemaining) : spent
                Text(heroAmount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                    .font(.cabin(size: 33, weight: .bold)).tracking(-0.8)
                    .foregroundStyle(isOverBudget ? Palette.coral : Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: heroAmount)

                if budgetLimit > 0 {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(spentBarColor)
                                .frame(width: 6, height: 6)
                            Text("Spent \(TodayWidgetFormatter.formatCompactCurrency(spent, code: currencyCode))")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                                .contentTransition(.numericText())
                        }
                        if upcomingBills > 0 {
                            Text("·")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted.opacity(0.6))
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(billsBarColor)
                                    .frame(width: 6, height: 6)
                                Text("Bills \(TodayWidgetFormatter.formatCompactCurrency(upcomingBills, code: currencyCode))")
                                    .font(.cabin(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.muted)
                                    .contentTransition(.numericText())
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }

            if budgetLimit > 0 {
                StackedBudgetBar(
                    budgetLimit: budgetLimit,
                    spent: spent,
                    upcomingBills: upcomingBills,
                    spentColor: spentBarColor,
                    billsColor: billsBarColor
                )
                .padding(.vertical, 4)
            } else {
                Text("Add budgets to your categories in settings to see your monthly plan.")
                    .font(.cabin(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    .padding(.vertical, 10)
            }

            HStack(spacing: 0) {
                metric(
                    title: "Total budget",
                    formattedText: TodayWidgetFormatter.formatCompactCurrency(budgetLimit, code: currencyCode),
                    tint: Palette.ink
                )
                metricDivider
                metric(
                    title: "On budget",
                    formattedText: activeBudgetCount > 0 ? "\(onBudgetCount)/\(activeBudgetCount)" : "—",
                    tint: onBudgetColor
                )
                metricDivider
                VStack(alignment: .leading, spacing: 5) {
                    Text("Days left").font(.cabin(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
                    Text(TodayWidgetFormatter.formatCompactNumber(daysRemaining))
                        .font(.cabin(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 22)
        .sheet(isPresented: $showingAdjustCycleSheet) {
            if let workspace = activeWorkspace {
                AdjustCycleDateSheet(
                    workspace: workspace,
                    cycleMonth: currentCycleMonth,
                    fallbackStartDay: fallbackStartDay
                )
            }
        }
    }

    private var metricDivider: some View {
        Rectangle().fill(Palette.line).frame(width: 1, height: 31).padding(.horizontal, 8)
    }

    private func metric(title: String, formattedText: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.cabin(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
            Text(formattedText)
                .font(.cabin(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.biloData, value: formattedText)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StackedBudgetBar: View {
    let budgetLimit: Int
    let spent: Int
    let upcomingBills: Int
    let spentColor: Color
    let billsColor: Color

    private var spentFraction: CGFloat {
        guard budgetLimit > 0 else { return 0 }
        return min(max(CGFloat(spent) / CGFloat(budgetLimit), 0), 1)
    }

    private var billsFraction: CGFloat {
        guard budgetLimit > 0, upcomingBills > 0 else { return 0 }
        let remainingTrack = max(1 - spentFraction, 0)
        return min(max(CGFloat(upcomingBills) / CGFloat(budgetLimit), 0), remainingTrack)
    }

    var body: some View {
        GeometryReader { proxy in
            let totalWidth = proxy.size.width
            let hasSpent = spentFraction > 0
            let hasBills = billsFraction > 0
            let gap: CGFloat = (hasSpent && hasBills) ? 2 : 0
            let rawSpentWidth = totalWidth * spentFraction
            let rawBillsWidth = totalWidth * billsFraction
            let spentWidth = hasSpent ? max(min(rawSpentWidth, totalWidth), 4) : 0
            let availableForBills = max(totalWidth - spentWidth - gap, 0)
            let billsWidth = hasBills ? min(max(rawBillsWidth, 4), availableForBills) : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.line.opacity(0.45))

                HStack(spacing: gap) {
                    if spentWidth > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(spentColor)
                            .frame(width: spentWidth)
                    }
                    if billsWidth > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(billsColor)
                            .frame(width: billsWidth)
                    }
                }
                .clipShape(Capsule())
                .animation(.biloData, value: spentFraction)
                .animation(.biloData, value: billsFraction)
            }
        }
        .frame(height: 12)
        .accessibilityLabel("Budget progress showing spent and upcoming bills")
    }
}

#Preview {
    BudgetCycleCard().padding().background(Palette.paper)
}
