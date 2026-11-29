import SwiftUI
import SwiftData

struct ManageCategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var categories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @Query private var budgetShifts: [BudgetShift]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    var workspaceId: UUID? = nil

    @State private var editingCategory: FinanceCategory?
    @State private var showingAddCategory = false

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] { categories.scoped(to: targetWorkspace) }

    private var cycleRule: CycleRule {
        WorkspaceManager.resolvedCycleRule(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var cycleStart: Date { FinanceMonthCycle.start(containing: .now, rule: cycleRule) }
    private var nextCycle: Date { FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule) }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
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

    private func formattedBalance(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func categoryColor(_ category: FinanceCategory) -> Color {
        CategoryStyle.color(named: category.colorName, categoryName: category.name)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("All Categories (\(scopedCategories.count))")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                    Spacer()
                }
                .padding(.horizontal, 2)

                if scopedCategories.isEmpty {
                    EmptyStateCard(icon: "tag", message: "No categories yet")
                } else {
                    VStack(spacing: 10) {
                        ForEach(scopedCategories) { category in
                            Button {
                                editingCategory = category
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: [categoryColor(category).opacity(0.24), categoryColor(category).opacity(0.12)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .overlay(
                                                Circle().strokeBorder(categoryColor(category).opacity(0.28), lineWidth: 1)
                                            )
                                            .frame(width: 44, height: 44)

                                        Image(systemName: category.icon)
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(categoryColor(category))
                                    }

                                    let adjustment = netShift(for: category)
                                    let effective = effectiveBudget(for: category)
                                    let hasBudget = category.budget > 0 || effective > 0
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(category.name)
                                                .font(.cabin(size: 16, weight: .semibold))
                                                .foregroundStyle(Palette.ink)

                                            if adjustment != 0 {
                                                let isIncoming = adjustment > 0
                                                let sign = isIncoming ? "+" : "-"
                                                let compact = TodayWidgetFormatter.formatCompactCurrency(abs(adjustment), code: currencyCode)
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
                                            HStack(spacing: 6) {
                                                if adjustment != 0 {
                                                    Text("Budget: \(formattedBalance(category.budget)) · \(formattedBalance(effective)) this cycle")
                                                        .font(.cabin(size: 13, weight: .medium))
                                                        .foregroundStyle(Palette.muted)
                                                } else {
                                                    Text("Budget: \(formattedBalance(category.budget))")
                                                        .font(.cabin(size: 13, weight: .medium))
                                                        .foregroundStyle(Palette.muted)
                                                }

                                                if category.trackInSafeToSpend {
                                                    Text("• Safe to spend")
                                                        .font(.cabin(size: 11, weight: .semibold))
                                                        .foregroundStyle(Palette.accent)
                                                }
                                            }
                                        } else {
                                            Text("No budget set")
                                                .font(.cabin(size: 12, weight: .medium))
                                                .foregroundStyle(Palette.muted)
                                        }
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Palette.muted)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .biloCard(cornerRadius: 18)
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                    }
                    .animation(.biloData, value: scopedCategories.map(\.persistentModelID))
                }
            }
            .padding(16)
        }
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("Manage Categories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddCategory = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                }
                .accessibilityLabel("Add category")
            }
        }
        .sheet(isPresented: $showingAddCategory, onDismiss: {
            TodayWidgetDataManager.shared.update(from: modelContext)
        }) {
            CategoryEditorSheet(workspaceId: targetWorkspace?.id)
        }
        .sheet(item: $editingCategory, onDismiss: {
            TodayWidgetDataManager.shared.update(from: modelContext)
        }) { cat in
            CategoryEditorSheet(category: cat, workspaceId: targetWorkspace?.id)
        }
    }
}
