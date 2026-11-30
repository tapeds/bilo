import SwiftUI
import SwiftData

struct CategoryEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    private let category: FinanceCategory?
    var workspaceId: UUID? = nil

    @State private var name: String
    @State private var budgetText: String
    @State private var trackInSafeToSpend: Bool
    @State private var selectedColorName: String
    @State private var selectedIcon: String
    @State private var showingBudgetEntry = false

    init(category: FinanceCategory? = nil, workspaceId: UUID? = nil) {
        self.category = category
        self.workspaceId = workspaceId ?? category?.workspaceId
        _name = State(initialValue: category?.name ?? "")
        _budgetText = State(initialValue: category != nil && category!.budget > 0 ? String(category!.budget) : "")
        _trackInSafeToSpend = State(initialValue: category?.trackInSafeToSpend ?? false)
        _selectedColorName = State(initialValue: category?.colorName ?? "mint")
        _selectedIcon = State(initialValue: category?.icon ?? "tag.fill")
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: workspaceId ?? category?.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: selectedColorName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var budgetAmount: Int {
        MoneyFormatter.parseInt(budgetText)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    // Live Preview Badge
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [selectedColor.opacity(0.28), selectedColor.opacity(0.12)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Circle().strokeBorder(selectedColor.opacity(0.35), lineWidth: 1.5)
                                )
                                .frame(width: 72, height: 72)
                                .shadow(color: selectedColor.opacity(0.25), radius: 10, y: 4)

                            Image(systemName: selectedIcon)
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(selectedColor)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .animation(.biloSelection, value: selectedColorName)
                        .animation(.biloSelection, value: selectedIcon)

                        Text(trimmedName.isEmpty ? "Category name" : trimmedName)
                            .font(.cabin(size: 18, weight: .semibold))
                            .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.ink)

                        if budgetAmount > 0 {
                            Text("Monthly budget: \(currencySymbol) \(MoneyFormatter.formatPlainNumber(budgetAmount, code: currencyCode))")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                                .contentTransition(.numericText())
                        } else {
                            Text("No monthly budget limit")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .animation(.biloData, value: budgetAmount)

                    // Name and Budget Inputs
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Category Name")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            TextField("e.g. Groceries, Entertainment", text: $name)
                                .font(.cabin(size: 16, weight: .medium))
                                .tint(Palette.accent)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .biloCard(cornerRadius: 14)
                        }

                        AmountTriggerCard(
                            label: "Monthly Budget (Optional)",
                            currencySymbol: currencySymbol,
                            formattedValue: budgetAmount > 0 ? MoneyFormatter.formatPlainNumber(budgetAmount, code: currencyCode) : "No limit",
                            action: { showingBudgetEntry = true }
                        )

                        if budgetAmount > 0 {
                            Toggle(isOn: $trackInSafeToSpend) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Track in Safe to Spend")
                                        .font(.cabin(size: 15, weight: .semibold))
                                        .foregroundStyle(Palette.ink)
                                    Text("Show on Overview and widget safe-to-spend cards")
                                        .font(.cabin(size: 12, weight: .regular))
                                        .foregroundStyle(Palette.muted)
                                }
                            }
                            .tint(Palette.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .biloCard(cornerRadius: 14)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }

                    // Color Palette Selector
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Color")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
                            ForEach(CategoryStyle.colors) { option in
                                Button {
                                    withAnimation(.biloSelection) {
                                        selectedColorName = option.name
                                    }
                                } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 38, height: 38)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Palette.ink, lineWidth: selectedColorName == option.name ? 2.5 : 0)
                                                .padding(-3)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.90))
                                .accessibilityLabel("\(option.label) color")
                            }
                        }
                        .padding(14)
                        .biloCard(cornerRadius: 16)
                    }

                    // Icon Selector
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Icon")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
                            ForEach(CategoryStyle.icons, id: \.self) { iconName in
                                Button {
                                    withAnimation(.biloSelection) {
                                        selectedIcon = iconName
                                    }
                                } label: {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(selectedIcon == iconName ? selectedColor.opacity(0.24) : Palette.cardElevated)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(selectedIcon == iconName ? selectedColor : Color.clear, lineWidth: 1.5)
                                            )
                                            .frame(width: 42, height: 42)

                                        Image(systemName: iconName)
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundStyle(selectedIcon == iconName ? selectedColor : Palette.muted)
                                    }
                                }
                                .buttonStyle(.biloSpring(scale: 0.90))
                                .accessibilityLabel("Icon \(iconName)")
                            }
                        }
                        .padding(14)
                        .biloCard(cornerRadius: 16)
                    }

                    if let category {
                        DestructiveDeleteButton(
                            label: "Delete Category",
                            dialogTitle: "Delete '\(category.name)'?",
                            dialogMessage: "This will remove the category and its budget. Past transactions will remain intact.",
                            confirmLabel: "Delete Category"
                        ) {
                            deleteCategory(category)
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(category == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: category == nil ? "Create" : "Save",
                saveDisabled: trimmedName.isEmpty,
                onCancel: { dismiss() },
                onSave: { saveCategory() }
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $showingBudgetEntry) {
            BalanceEntrySheet(
                balanceText: $budgetText,
                currencySymbol: currencySymbol,
                currencyCode: currencyCode,
                title: "Set budget",
                subtitle: "Monthly budget",
                buttonTitle: "Set budget"
            )
        }
    }

    private func saveCategory() {
        guard !trimmedName.isEmpty else { return }
        if let category {
            let oldName = category.name
            category.name = trimmedName
            category.budget = budgetAmount
            category.trackInSafeToSpend = budgetAmount > 0 ? trackInSafeToSpend : false
            category.colorName = selectedColorName
            category.icon = selectedIcon
            if oldName != trimmedName {
                FinanceLedger(modelContext: modelContext).cascadeCategoryRename(
                    categoryId: category.entityId,
                    from: oldName,
                    to: trimmedName,
                    workspaceId: category.workspaceId ?? targetWorkspace?.id
                )
            }
        } else {
            let newCategory = FinanceCategory(
                name: trimmedName,
                icon: selectedIcon,
                budget: budgetAmount,
                colorName: selectedColorName,
                workspaceId: targetWorkspace?.id,
                trackInSafeToSpend: budgetAmount > 0 ? trackInSafeToSpend : false
            )
            modelContext.insert(newCategory)
        }
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private func deleteCategory(_ cat: FinanceCategory) {
        modelContext.delete(cat)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
