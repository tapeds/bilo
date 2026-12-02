import SwiftUI
import SwiftData

struct WorkspaceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    var workspace: FinanceWorkspace?
    var onSaved: ((FinanceWorkspace) -> Void)?

    @State private var name: String = ""
    @State private var selectedIcon: String = "square.grid.2x2.fill"
    @State private var selectedColor: String = "mint"
    @State private var selectedCurrency: String = "IDR"

    private let availableIcons = [
        "square.grid.2x2.fill", "airplane", "briefcase.fill", "cart.fill",
        "heart.fill", "house.fill", "gamecontroller.fill", "cup.and.saucer.fill",
        "car.fill", "gift.fill", "book.fill", "dollarsign.circle.fill",
        "sparkles", "building.2.fill", "wallet.pass.fill", "chart.pie.fill"
    ]

    private var isEditing: Bool { workspace != nil }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    previewSection
                    nameSection
                    iconSection
                    colorSection
                    currencySection
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle(isEditing ? "Edit Workspace" : "New Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: isEditing ? "Save" : "Create",
                saveDisabled: !canSave,
                saveAccessibilityIdentifier: "workspaceEditor.saveButton",
                onCancel: { dismiss() },
                onSave: { saveWorkspace() }
            )
            .onAppear {
                if let workspace {
                    name = workspace.name
                    selectedIcon = workspace.icon
                    selectedColor = workspace.colorName
                    selectedCurrency = workspace.currencyCode
                } else {
                    selectedCurrency = preferences.first?.currencyCode ?? "IDR"
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var previewColor: Color {
        CategoryStyle.color(named: selectedColor)
    }

    private var previewSection: some View {
        HStack(spacing: 14) {
            Image(systemName: selectedIcon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(previewColor)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .background(Palette.paper, in: Circle())
                .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workspace Name" : name)
                    .font(.cabin(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text(selectedCurrency)
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(previewColor)
                    .contentTransition(.numericText())
            }
            Spacer()
        }
        .padding(14)
        .biloCard(cornerRadius: 14)
        .animation(.biloSelection, value: selectedIcon)
        .animation(.biloSelection, value: selectedColor)
        .animation(.biloSelection, value: selectedCurrency)
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            TextField("e.g. Japan trip", text: $name)
                .font(.cabin(size: 16, weight: .medium))
                .foregroundStyle(Palette.ink)
                .tint(previewColor)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .biloCard(cornerRadius: 14)
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Icon")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(availableIcons, id: \.self) { icon in
                    Button {
                        withAnimation(.biloSelection) {
                            selectedIcon = icon
                        }
                    } label: {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(selectedIcon == icon ? Palette.paper : Palette.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                selectedIcon == icon ? previewColor : Palette.paper,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(selectedIcon == icon ? Color.clear : Palette.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.biloSpring(scale: 0.90))
                }
            }
            .padding(12)
            .biloCard(cornerRadius: 14)
        }
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(CategoryStyle.colors) { option in
                    Button {
                        withAnimation(.biloSelection) {
                            selectedColor = option.name
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.color)
                                .frame(width: 38, height: 38)
                            if selectedColor == option.name {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Palette.paper)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    }
                    .buttonStyle(.biloSpring(scale: 0.90))
                }
            }
            .padding(14)
            .biloCard(cornerRadius: 14)
        }
    }

    private var currencySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Currency")
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            Menu {
                ForEach(WorkspaceManager.availableCurrencies, id: \.self) { curr in
                    Button {
                        selectedCurrency = curr
                    } label: {
                        if selectedCurrency == curr {
                            Label(curr, systemImage: "checkmark")
                        } else {
                            Text(curr)
                        }
                    }
                }
            } label: {
                HStack {
                    Text(selectedCurrency)
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .biloCard(cornerRadius: 14)
            }
        }
    }

    private func saveWorkspace() {
        guard canSave else { return }
        let targetWorkspace = FinanceLedger(modelContext: modelContext).saveWorkspace(
            workspace,
            name: name,
            icon: selectedIcon,
            colorName: selectedColor,
            currencyCode: selectedCurrency,
            activeWorkspaceIdString: activeWorkspaceIdString
        )
        onSaved?(targetWorkspace)
        dismiss()
    }
}
