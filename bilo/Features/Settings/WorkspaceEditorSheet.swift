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

    private let currencies = [
        "IDR", "USD", "EUR", "JPY", "GBP", "SGD", "AUD", "CAD", "CHF", "CNY", "KRW", "MYR", "THB"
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

                    saveButton
                        .padding(.top, 10)
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(isEditing ? "Edit Workspace" : "New Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveWorkspace() }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(canSave ? Palette.system : Palette.muted)
                        .disabled(!canSave)
                }
            }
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
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(previewColor)
                .frame(width: 50, height: 50)
                .background(previewColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 15))

            VStack(alignment: .leading, spacing: 4) {
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workspace Name" : name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.ink)
                Text(selectedCurrency)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(previewColor, in: Capsule())
            }
            Spacer()
        }
        .padding(16)
        .biloCard(cornerRadius: 18)
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("NAME")
                .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)

            TextField("e.g. Japan trip", text: $name)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.ink)
                .tint(previewColor)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .biloCard(cornerRadius: 14)
        }
    }

    private var iconSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ICON")
                .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(availableIcons, id: \.self) { icon in
                    Button {
                        selectedIcon = icon
                    } label: {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(selectedIcon == icon ? Palette.paper : Palette.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                selectedIcon == icon ? previewColor : Palette.line.opacity(0.6),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .biloCard(cornerRadius: 16)
        }
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COLOR")
                .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(CategoryStyle.colors) { option in
                    Button {
                        selectedColor = option.name
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.color)
                                .frame(width: 38, height: 38)
                            if selectedColor == option.name {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Palette.paper)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .biloCard(cornerRadius: 16)
        }
    }

    private var currencySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CURRENCY")
                .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)

            Menu {
                ForEach(currencies, id: \.self) { curr in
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
                        .font(.system(size: 16, weight: .semibold))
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

    private var saveButton: some View {
        Button(action: saveWorkspace) {
            Text(isEditing ? "Save changes" : "Create workspace")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.paper)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(canSave ? previewColor : Palette.muted, in: Capsule())
        }
        .buttonStyle(.biloSpring(scale: 0.98))
        .disabled(!canSave)
    }

    private func saveWorkspace() {
        guard canSave else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        let targetWorkspace: FinanceWorkspace
        if let existing = workspace {
            existing.name = trimmedName
            existing.icon = selectedIcon
            existing.colorName = selectedColor
            existing.currencyCode = selectedCurrency
            targetWorkspace = existing
        } else {
            let newWs = FinanceWorkspace(
                name: trimmedName,
                icon: selectedIcon,
                colorName: selectedColor,
                currencyCode: selectedCurrency,
                isDefault: false
            )
            modelContext.insert(newWs)
            targetWorkspace = newWs
        }

        if let preference = preferences.first, (targetWorkspace.isDefault || targetWorkspace.id.uuidString == activeWorkspaceIdString) {
            preference.currencyCode = selectedCurrency
        }

        FinanceSyncCoordinator.saveAndSync(modelContext)
        TodayWidgetDataManager.shared.update(from: modelContext)
        onSaved?(targetWorkspace)
        dismiss()
    }
}
