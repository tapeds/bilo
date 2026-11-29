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
        categories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var budgetedCategories: [FinanceCategory] {
        workspaceCategories.filter { $0.budget > 0 }
    }

    private var unbudgetedCategories: [FinanceCategory] {
        workspaceCategories.filter { $0.budget <= 0 }
    }

    private func formatCurrency(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func formatCompact(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCompactCurrency(amount, code: currencyCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Overall Cycle Summary Card
                    cycleSummaryCard

                    // Tracked Categories Section
                    trackedCategoriesSection

                    // Quick Manage Section
                    quickManageSection

                    // Link to Full Category Manager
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
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Safe to Spend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                }
            }
            .sheet(isPresented: $showingManageCategories) {
                NavigationStack {
                    ManageCategoriesView(workspaceId: targetWorkspace?.id)
                }
            }
        }
    }

    // MARK: - Cycle Summary Card

    private var cycleSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DAILY ALLOWANCE")
                        .font(.cabin(size: 11, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .tracking(0.6)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(safePerDay))
                            .font(.cabin(size: 26, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("/ day")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11, weight: .semibold))
                    Text("\(daysRemaining) \(daysRemaining == 1 ? "day" : "days") left")
                        .font(.cabin(size: 12, weight: .semibold))
                }
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Palette.accent.opacity(0.12))
                .clipShape(Capsule())
            }

            Divider()
                .overlay(Palette.line.opacity(0.5))

            // Today's Spent vs Daily Target
            let isOverLimit = safePerDay > 0 && spentToday > safePerDay
            let progressFraction = safePerDay > 0 ? min(Double(spentToday) / Double(safePerDay), 1.0) : (spentToday > 0 ? 1.0 : 0.0)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Spent today: \(formatCurrency(spentToday))")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(isOverLimit ? Palette.coral : Palette.ink)

                    Spacer()

                    if isOverLimit {
                        Text("\(formatCompact(spentToday - safePerDay)) over limit")
                            .font(.cabin(size: 12, weight: .bold))
                            .foregroundStyle(Palette.coral)
                    } else if safePerDay > 0 {
                        Text("\(formatCompact(max(safePerDay - spentToday, 0))) remaining today")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                // Progress Bar
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Palette.line.opacity(0.4))

                        Capsule()
                            .fill(isOverLimit ? Palette.coral : Palette.green)
                            .frame(width: max(proxy.size.width * CGFloat(progressFraction), spentToday > 0 ? 6 : 0))
                    }
                }
                .frame(height: 6)
            }

            if totalBudget > 0 {
                HStack {
                    Text("Tracked cycle pool:")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Text(formatCurrency(totalBudget))
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .padding(16)
        .biloCard(cornerRadius: 18)
    }

    // MARK: - Tracked Categories Section

    private var trackedCategoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TRACKED DAILY CATEGORIES (\(items.count))")
                    .font(.cabin(size: 11, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .tracking(0.6)

                Spacer()
            }

            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 24))
                        .foregroundStyle(Palette.muted)
                    Text("No categories tracked yet")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("Turn on tracking below for discretionary spending like Food or Transit to get daily limits.")
                        .font(.cabin(size: 12, weight: .regular))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
                .biloCard(cornerRadius: 16)
            } else {
                ForEach(items) { item in
                    categoryBreakdownRow(item)
                }
            }
        }
    }

    private func categoryBreakdownRow(_ item: CategorySafeToSpendItem) -> some View {
        let isOverToday = item.safePerDay > 0 && item.spentToday > item.safePerDay
        let isExhausted = item.totalBudget > 0 && item.remainingBudget <= 0
        let todayProgress = item.safePerDay > 0 ? min(Double(item.spentToday) / Double(item.safePerDay), 1.0) : (item.spentToday > 0 ? 1.0 : 0.0)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(item.color.opacity(0.18))
                        .frame(width: 36, height: 36)
                    Image(systemName: item.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(item.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("\(formatCompact(item.remainingBudget)) left of \(formatCompact(item.totalBudget)) cycle")
                        .font(.cabin(size: 12, weight: .regular))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(formatCurrency(item.safePerDay))
                            .font(.cabin(size: 16, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("/ day")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    if isOverToday {
                        Text("\(formatCompact(item.spentToday - item.safePerDay)) over today")
                            .font(.cabin(size: 11, weight: .bold))
                            .foregroundStyle(Palette.coral)
                    } else if isExhausted {
                        Text("Budget exhausted")
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                    } else if item.spentToday > 0 {
                        Text("\(formatCompact(item.spentToday)) spent today")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    } else {
                        Text("No spend today")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }

            // Category progress bar
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Palette.line.opacity(0.4))
                    Capsule()
                        .fill(isOverToday ? Palette.coral : item.color)
                        .frame(width: max(proxy.size.width * CGFloat(todayProgress), item.spentToday > 0 ? 5 : 0))
                }
            }
            .frame(height: 5)
        }
        .padding(14)
        .biloCard(cornerRadius: 16)
    }

    // MARK: - Quick Manage Section

    private var quickManageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SAFE TO SPEND INCLUSION")
                    .font(.cabin(size: 11, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .tracking(0.6)

                Spacer()
            }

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
                            Divider()
                                .overlay(Palette.line.opacity(0.35))
                                .padding(.leading, 40)
                        }
                    }
                }
            }
            .biloCard(cornerRadius: 16)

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
            Circle()
                .fill(catColor)
                .frame(width: 8, height: 8)

            Image(systemName: cat.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(cat.name)
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text("Budget: \(formatCurrency(cat.budget))")
                    .font(.cabin(size: 12, weight: .regular))
                    .foregroundStyle(Palette.muted)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { cat.trackInSafeToSpend },
                set: { newValue in
                    withAnimation(.biloSelection) {
                        cat.trackInSafeToSpend = newValue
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
