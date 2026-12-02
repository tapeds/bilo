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

    private var snapshot: WorkspaceSnapshot {
        WorkspaceSnapshot.build(
            workspace: targetWorkspace,
            preferences: preferences.first,
            categories: categories,
            shifts: budgetShifts
        )
    }

    private var scopedCategories: [FinanceCategory] { snapshot.categories }
    private var currencyCode: String { snapshot.currencyCode }

    private func effectiveBudget(for category: FinanceCategory) -> Int {
        snapshot.effectiveBudget(for: category)
    }

    private func netShift(for category: FinanceCategory) -> Int {
        snapshot.netShift(for: category.name)
    }

    private func formattedBalance(_ amount: Int) -> String {
        MoneyFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func categoryColor(_ category: FinanceCategory) -> Color {
        CategoryStyle.color(named: category.colorName, categoryName: category.name)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                Text("All categories (\(scopedCategories.count))")
                    .font(.cabin(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 4)

                if scopedCategories.isEmpty {
                    EmptyStateCard(icon: "tag", message: "No categories yet")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(scopedCategories.enumerated()), id: \.element.persistentModelID) { index, category in
                            if index > 0 {
                                Rectangle()
                                    .fill(Palette.hairline)
                                    .frame(height: 1)
                                    .padding(.leading, 48)
                            }

                            Button {
                                editingCategory = category
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: category.icon)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(categoryColor(category))
                                        .frame(width: 22)

                                    let adjustment = netShift(for: category)
                                    let effective = effectiveBudget(for: category)
                                    let hasBudget = category.budget > 0 || effective > 0
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(category.name)
                                                .font(.cabin(size: 15, weight: .medium))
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
                                                        .monospacedDigit()
                                                }
                                                .foregroundStyle(isIncoming ? Palette.accent : Palette.muted)
                                            }
                                        }

                                        if hasBudget {
                                            HStack(spacing: 5) {
                                                if adjustment != 0 {
                                                    Text("Budget: \(formattedBalance(category.budget)) · \(formattedBalance(effective)) this cycle")
                                                        .font(.cabin(size: 12, weight: .medium))
                                                        .monospacedDigit()
                                                        .foregroundStyle(Palette.muted)
                                                } else {
                                                    Text("Budget: \(formattedBalance(category.budget))")
                                                        .font(.cabin(size: 12, weight: .medium))
                                                        .monospacedDigit()
                                                        .foregroundStyle(Palette.muted)
                                                }

                                                if category.trackInSafeToSpend {
                                                    Text("· Safe to spend")
                                                        .font(.cabin(size: 11, weight: .semibold))
                                                        .foregroundStyle(Palette.accent)
                                                }
                                            }
                                            .lineLimit(1)
                                        } else {
                                            Text("No budget set")
                                                .font(.cabin(size: 12, weight: .medium))
                                                .foregroundStyle(Palette.muted)
                                        }
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Palette.muted.opacity(0.6))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.biloRow)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .biloCard(cornerRadius: 14)
                    .animation(.biloData, value: scopedCategories.map(\.persistentModelID))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 36)
        }
        .biloSheetEdgeFade()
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
        .sheet(isPresented: $showingAddCategory) {
            CategoryEditorSheet(workspaceId: targetWorkspace?.id)
        }
        .sheet(item: $editingCategory) { cat in
            CategoryEditorSheet(category: cat, workspaceId: targetWorkspace?.id)
        }
    }
}
