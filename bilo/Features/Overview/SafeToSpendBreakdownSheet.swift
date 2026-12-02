import SwiftUI
import SwiftData

struct SafeToSpendBreakdownSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var categories: [FinanceCategory]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let safePerDay: Int
    let spentToday: Int
    let totalBudget: Int
    let daysRemaining: Int
    let currencyCode: String
    let items: [CategorySafeToSpendItem]

    @State private var showingManageCategories = false

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var workspaceCategories: [FinanceCategory] {
        categories.scoped(to: targetWorkspace)
    }

    private var budgetedCategories: [FinanceCategory] {
        workspaceCategories.filter { $0.budget > 0 }
    }

    private var unbudgetedCategories: [FinanceCategory] {
        workspaceCategories.filter { $0.budget <= 0 }
    }

    private func formatCurrency(_ amount: Int) -> String {
        MoneyFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func formatCompact(_ amount: Int) -> String {
        MoneyFormatter.formatCompactCurrency(amount, code: currencyCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    cycleSummaryCard

                    trackedCategoriesSection

                    quickManageSection

                    Button {
                        showingManageCategories = true
                    } label: {
                        HStack {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Manage Category Budgets")
                                .font(.cabin(size: 14, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }
                        .foregroundStyle(Palette.ink)
                        .padding(14)
                        .biloCard(cornerRadius: 14)
                    }
                    .buttonStyle(.biloSpring(scale: 0.98))
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .biloSheetEdgeFade()
            .navigationTitle("Safe to Spend")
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
            .sheet(isPresented: $showingManageCategories) {
                NavigationStack {
                    ManageCategoriesView(workspaceId: targetWorkspace?.id)
                }
                .presentationBackground(Palette.paper)
            }
        }
        .presentationBackground(Palette.paper)
    }

    private var cycleSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily allowance")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(safePerDay))
                            .font(.cabin(size: 34, weight: .bold))
                            .monospacedDigit()
                            .tracking(-0.8)
                            .foregroundStyle(Palette.ink)
                        Text("/ day")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                Spacer()

                Text("\(daysRemaining) \(daysRemaining == 1 ? "day" : "days") left")
                    .font(.cabin(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
            }

            let overallStatus = SafeToSpendStatus.evaluate(
                totalBudget: totalBudget,
                safePerDay: safePerDay,
                spentToday: spentToday
            )
            let isOverLimit: Bool = {
                if case .overToday = overallStatus { return true }
                return false
            }()
            let progressFraction = FinanceMath.progressFraction(spentToday, of: safePerDay)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Spent today: \(formatCurrency(spentToday))")
                        .font(.cabin(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isOverLimit ? Palette.coral : Palette.ink)

                    Spacer()

                    if isOverLimit {
                        Text("\(formatCompact(spentToday - safePerDay)) over limit")
                            .font(.cabin(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.coral)
                    } else if safePerDay > 0 {
                        Text("\(formatCompact(max(safePerDay - spentToday, 0))) left today")
                            .font(.cabin(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(overallStatus == .atLimit ? Palette.yellow : Palette.muted)
                    }
                }

                LinearProgressBar(progress: progressFraction, tint: overallStatus.color, height: 5, trackOpacity: 0.45)
            }

            if totalBudget > 0 {
                HStack(spacing: 4) {
                    Text("Tracked cycle pool:")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Text(formatCurrency(totalBudget))
                        .font(.cabin(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                }
            }

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .padding(.top, 2)
        }
        .padding(.top, 4)
    }

    private var trackedCategoriesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tracked categories (\(items.count))")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            if items.isEmpty {
                EmptyStateCard(
                    icon: "tray",
                    message: "No categories tracked yet",
                    subtitle: "Turn on tracking below for discretionary spending like Food or Transit to get daily limits."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 1)
                                .padding(.leading, 48)
                        }
                        categoryBreakdownRow(item)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .biloCard(cornerRadius: 14)
            }
        }
    }

    private func categoryBreakdownRow(_ item: CategorySafeToSpendItem) -> some View {
        let catStatus = SafeToSpendStatus.evaluate(
            totalBudget: item.totalBudget,
            safePerDay: item.safePerDay,
            spentToday: item.spentToday,
            remainingBudget: item.remainingBudget
        )
        let isOverToday: Bool = {
            if case .overToday = catStatus { return true }
            return false
        }()
        let todayProgress = FinanceMath.progressFraction(item.spentToday, of: item.safePerDay)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(item.color)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    Text("\(formatCompact(item.remainingBudget)) left of \(formatCompact(item.totalBudget)) cycle")
                        .font(.cabin(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(formatCurrency(item.safePerDay))
                            .font(.cabin(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink)
                        Text("/ day")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    if isOverToday {
                        Text("\(formatCompact(item.spentToday - item.safePerDay)) over today")
                            .font(.cabin(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.coral)
                    } else if catStatus == .exhausted {
                        Text("Budget exhausted")
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                    } else if item.spentToday > 0 {
                        Text("\(formatCompact(item.spentToday)) spent today")
                            .font(.cabin(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(catStatus == .atLimit ? Palette.yellow : Palette.muted)
                    } else {
                        Text("No spend today")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }

            LinearProgressBar(
                progress: todayProgress,
                tint: (isOverToday || catStatus == .exhausted) ? Palette.coral : (catStatus == .atLimit ? Palette.yellow : item.color),
                height: 4,
                trackOpacity: 0.4
            )
            .padding(.leading, 34)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    private var quickManageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Include in safe to spend")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if budgetedCategories.isEmpty {
                    Text("No categories with budgets found.")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .padding(16)
                } else {
                    ForEach(budgetedCategories) { cat in
                        quickManageRow(for: cat)

                        if cat.persistentModelID != budgetedCategories.last?.persistentModelID {
                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 1)
                                .padding(.leading, 48)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .biloCard(cornerRadius: 14)

            if !unbudgetedCategories.isEmpty {
                Text("Categories without a budget cannot be tracked in daily Safe-to-Spend.")
                    .font(.cabin(size: 11, weight: .regular))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func quickManageRow(for cat: FinanceCategory) -> some View {
        let catColor = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
        return HStack(spacing: 12) {
            Image(systemName: cat.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(catColor)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(cat.name)
                    .font(.cabin(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("Budget: \(formatCurrency(cat.budget))")
                    .font(.cabin(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { cat.trackInSafeToSpend },
                set: { newValue in
                    withAnimation(.biloSelection) {
                        FinanceLedger(modelContext: modelContext).setCategorySafeToSpendTracking(cat, tracked: newValue)
                    }
                }
            ))
            .labelsHidden()
            .tint(Palette.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
