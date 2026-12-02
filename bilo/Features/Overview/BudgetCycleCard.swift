import SwiftUI
import SwiftData

struct BudgetCycleCard: View {
    let snapshot: WorkspaceSnapshot
    let fallbackStartDay: Int
    var onOpenBudgets: (() -> Void)? = nil

    @State private var showingAdjustCycleSheet = false

    private var activeWorkspace: FinanceWorkspace? { snapshot.workspace }
    private var cycleRule: CycleRule { snapshot.cycleRule }
    private var currencyCode: String { snapshot.currencyCode }
    private var budgetLimit: Int { snapshot.totalBudget }
    private var currentCycleMonth: CycleMonth { snapshot.currentCycleMonth }
    private var cycleStart: Date { snapshot.cycleStart }
    private var daysRemaining: Int { snapshot.daysRemainingAfterToday }
    private var spent: Int { snapshot.spendingSummary.totalExpenses }
    private var upcomingBills: Int { snapshot.upcomingBillsInCycle }
    private var freeRemaining: Int { snapshot.freeRemainingBudget }
    private var isOverBudget: Bool { snapshot.isOverBudget }
    private var isAtBudgetLimit: Bool { snapshot.isAtBudgetLimit }
    private var usedPercent: Int { snapshot.usedPercent }
    private var activeBudgetCount: Int { snapshot.activeBudgetCount }
    private var overBudgetCount: Int { snapshot.overBudgetCount }
    private var onBudgetCount: Int { snapshot.onBudgetCount }
    private var health: BudgetHealth { snapshot.budgetHealth }

    private var statusTitle: String {
        guard budgetLimit > 0 else { return "No budget set" }
        if isOverBudget {
            return "Over budget"
        }
        if isAtBudgetLimit {
            return "Budget reached"
        }
        return upcomingBills > 0 ? "Left after bills" : "Left in budget"
    }

    private var statusColor: Color {
        guard budgetLimit > 0 else { return Palette.muted }
        return health.color
    }

    private var spentBarColor: Color { health.color }

    private var billsBarColor: Color {
        isOverBudget ? Palette.coral.opacity(0.45) : Palette.ink.opacity(0.28)
    }

    private var headerBadgeText: String? {
        guard activeBudgetCount > 0 else { return nil }
        if overBudgetCount > 0 {
            return "\(overBudgetCount) over budget"
        }
        return "\(usedPercent)% used"
    }

    private var headerBadgeColor: Color {
        guard activeBudgetCount > 0 else { return Palette.muted }
        if overBudgetCount > 0 || isOverBudget || isAtBudgetLimit {
            return health.color
        }
        return Palette.muted
    }

    private var onBudgetColor: Color {
        guard activeBudgetCount > 0 else { return Palette.muted }
        return overBudgetCount > 0 ? health.color : Palette.green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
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
                                    .fill(Palette.ink)
                                    .frame(width: 4, height: 4)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Adjust current cycle start date")
                    .accessibilityIdentifier("overview.adjustCycleButton")
                } else {
                    Text(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule))
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                if let headerBadgeText {
                    Text(headerBadgeText)
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(headerBadgeColor)
                        .contentTransition(.numericText())
                }
            }

            if let onOpenBudgets {
                Button(action: onOpenBudgets) {
                    heroContent
                }
                .buttonStyle(.biloSpring(scale: 0.99))
            } else {
                heroContent
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private var heroContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle)
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(statusColor)

                let heroAmount = budgetLimit > 0 ? abs(freeRemaining) : spent
                Text(MoneyFormatter.formatCurrency(heroAmount, code: currencyCode))
                    .font(.cabin(size: 40, weight: .bold))
                    .monospacedDigit()
                    .tracking(-1.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(isOverBudget ? Palette.coral : Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: heroAmount)

                if budgetLimit > 0 {
                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(spentBarColor)
                                .frame(width: 5, height: 5)
                            Text("Spent \(MoneyFormatter.formatCompactCurrency(spent, code: currencyCode))")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                                .contentTransition(.numericText())
                        }
                        if upcomingBills > 0 {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(billsBarColor)
                                    .frame(width: 5, height: 5)
                                Text("Bills \(MoneyFormatter.formatCompactCurrency(upcomingBills, code: currencyCode))")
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
            } else {
                Text("Tap to set category budgets for this cycle.")
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }

            HStack(spacing: 0) {
                metric(
                    title: "Total budget",
                    formattedText: MoneyFormatter.formatCompactCurrency(budgetLimit, code: currencyCode),
                    tint: Palette.ink
                )
                metricDivider
                metric(
                    title: "On budget",
                    formattedText: activeBudgetCount > 0 ? "\(onBudgetCount)/\(activeBudgetCount)" : "—",
                    tint: onBudgetColor
                )
                metricDivider
                metric(
                    title: "Days left",
                    formattedText: MoneyFormatter.formatCompactNumber(daysRemaining),
                    tint: Palette.ink
                )
            }
            .padding(.top, 2)
        }
        .contentShape(Rectangle())
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 1, height: 28)
            .padding(.horizontal, 12)
    }

    private func metric(title: String, formattedText: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.cabin(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
            Text(formattedText)
                .font(.cabin(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.biloData, value: formattedText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        return (CGFloat(spent) / CGFloat(budgetLimit)).clamped(to: 0...1)
    }

    private var billsFraction: CGFloat {
        guard budgetLimit > 0, upcomingBills > 0 else { return 0 }
        let remainingTrack = max(1 - spentFraction, 0)
        return (CGFloat(upcomingBills) / CGFloat(budgetLimit)).clamped(to: 0...remainingTrack)
    }

    var body: some View {
        GeometryReader { proxy in
            let totalWidth = proxy.size.width
            let hasSpent = spentFraction > 0
            let hasBills = billsFraction > 0
            let gap: CGFloat = (hasSpent && hasBills) ? 2 : 0
            let rawSpentWidth = totalWidth * spentFraction
            let rawBillsWidth = totalWidth * billsFraction
            let spentWidth = hasSpent ? max(min(rawSpentWidth, totalWidth), 3) : 0
            let availableForBills = max(totalWidth - spentWidth - gap, 0)
            let billsWidth = hasBills ? min(max(rawBillsWidth, 3), availableForBills) : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.line.opacity(0.55))

                HStack(spacing: gap) {
                    if spentWidth > 0 {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(spentColor)
                            .frame(width: spentWidth)
                    }
                    if billsWidth > 0 {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(billsColor)
                            .frame(width: billsWidth)
                    }
                }
                .clipShape(Capsule())
                .animation(.biloData, value: spentFraction)
                .animation(.biloData, value: billsFraction)
            }
        }
        .frame(height: 6)
        .accessibilityLabel("Budget progress showing spent and upcoming bills")
    }
}

#Preview {
    BudgetCycleCard(
        snapshot: WorkspaceSnapshot.build(workspace: nil, preferences: nil),
        fallbackStartDay: 1
    )
    .padding()
    .background(Palette.paper)
}
