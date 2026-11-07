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
    @State private var selectedColorName: String
    @State private var selectedIcon: String
    @State private var showingDeleteAlert = false
    @State private var showingBudgetEntry = false

    init(category: FinanceCategory? = nil, workspaceId: UUID? = nil) {
        self.category = category
        self.workspaceId = workspaceId ?? category?.workspaceId
        _name = State(initialValue: category?.name ?? "")
        _budgetText = State(initialValue: category != nil && category!.budget > 0 ? String(category!.budget) : "")
        _selectedColorName = State(initialValue: category?.colorName ?? "mint")
        _selectedIcon = State(initialValue: category?.icon ?? "tag.fill")
    }

    private var targetWorkspace: FinanceWorkspace? {
        if let wid = workspaceId ?? category?.workspaceId {
            return workspaces.first { $0.id == wid }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencySymbol: String {
        switch currencyCode {
        case "IDR": return "Rp"
        case "JPY": return "¥"
        default: return "$"
        }
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: selectedColorName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var budgetAmount: Int {
        Int(budgetText.filter(\.isNumber)) ?? 0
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
                        }

                        Text(trimmedName.isEmpty ? "Category name" : trimmedName)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.ink)

                        if budgetAmount > 0 {
                            Text("Monthly budget: \(currencySymbol) \(budgetAmount.formatted(.number.locale(Locale(identifier: "id_ID"))))")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        } else {
                            Text("No monthly budget limit")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)

                    // Name and Budget Inputs
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Category Name")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            TextField("e.g. Groceries, Entertainment", text: $name)
                                .font(.system(size: 16, weight: .medium))
                                .tint(Palette.accent)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .biloCard(cornerRadius: 14)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Monthly Budget (Optional)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            Button { showingBudgetEntry = true } label: {
                                HStack(spacing: 10) {
                                    Text(currencySymbol)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Palette.muted)
                                    let budgetVal = Int(budgetText) ?? 0
                                    Text(budgetVal > 0 ? budgetVal.formatted(.number.locale(Locale(identifier: "id_ID"))) : "No limit")
                                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                                        .foregroundStyle(budgetVal > 0 ? Palette.ink : Palette.muted)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Palette.muted)
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .biloCard(cornerRadius: 14)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Color Palette Selector
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Color")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
                            ForEach(CategoryStyle.colors) { option in
                                Button {
                                    selectedColorName = option.name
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
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
                            ForEach(CategoryStyle.icons, id: \.self) { iconName in
                                Button {
                                    selectedIcon = iconName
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

                    // Save / Create Button
                    Button(action: saveCategory) {
                        Text(category == nil ? "Create Category" : "Save Changes")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.paper)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                LinearGradient(
                                    colors: [Palette.system, Palette.system.opacity(0.88)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: Capsule()
                            )
                            .shadow(color: Color.white.opacity(0.18), radius: 10, y: 3)
                    }
                    .buttonStyle(.biloSpring(scale: 0.96))
                    .disabled(trimmedName.isEmpty)
                    .opacity(trimmedName.isEmpty ? 0.5 : 1)
                    .padding(.top, 6)

                    if let category {
                        Button {
                            showingDeleteAlert = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                Text("Delete Category")
                            }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Palette.coral.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.biloSpring(scale: 0.96))
                        .confirmationDialog(
                            "Delete '\(category.name)'?",
                            isPresented: $showingDeleteAlert,
                            titleVisibility: .visible
                        ) {
                            Button("Delete Category", role: .destructive) {
                                deleteCategory(category)
                            }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("This will remove the category and its budget. Past transactions will remain intact.")
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(category == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $showingBudgetEntry) {
            BalanceEntrySheet(
                balanceText: $budgetText,
                currencySymbol: currencySymbol,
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
            category.colorName = selectedColorName
            category.icon = selectedIcon
            if oldName != trimmedName {
                FinanceSyncCoordinator.cascadeCategoryRename(from: oldName, to: trimmedName, in: modelContext)
            }
        } else {
            let newCategory = FinanceCategory(
                name: trimmedName,
                icon: selectedIcon,
                budget: budgetAmount,
                colorName: selectedColorName,
                workspaceId: targetWorkspace?.id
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
