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
        if let workspaceId {
            return workspaces.first { $0.id == workspaceId }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] {
        categories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        targetWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: .now, rule: cycleRule)
    }
    private var nextCycle: Date {
        FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule)
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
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
                                        Text(category.name)
                                            .font(.cabin(size: 16, weight: .semibold))
                                            .foregroundStyle(Palette.ink)
                                        if hasBudget {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text("Budget: \(formattedBalance(category.budget))")
                                                        .font(.cabin(size: 13, weight: .medium))
                                                        .foregroundStyle(Palette.muted)
                                                    if category.trackInSafeToSpend {
                                                        Text("• Safe to spend")
                                                            .font(.cabin(size: 11, weight: .semibold))
                                                            .foregroundStyle(Palette.accent)
                                                    }
                                                }

                                                if adjustment != 0 {
                                                    let sign = adjustment > 0 ? "+" : "-"
                                                    let compactAdj = TodayWidgetFormatter.formatCompactCurrency(abs(adjustment), code: currencyCode)
                                                    Text("\(formattedBalance(effective)) this cycle (\(sign)\(compactAdj))")
                                                        .font(.cabin(size: 12, weight: .semibold))
                                                        .foregroundStyle(adjustment > 0 ? Palette.accent : Palette.muted)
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
