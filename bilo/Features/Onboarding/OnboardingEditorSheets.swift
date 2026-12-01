import SwiftUI

struct OnboardingCustomCategorySheet: View {
    let currencyCode: String
    let onSave: (OnboardingCategoryDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var budgetText = ""
    @State private var selectedColorName = "mint"
    @State private var selectedIcon = "tag.fill"
    @State private var showingBudgetEntry = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var budgetAmount: Int {
        MoneyFormatter.parseInt(budgetText)
    }

    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: selectedColorName)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        TextField("e.g. Coffee", text: $name)
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Monthly budget")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button {
                            showingBudgetEntry = true
                        } label: {
                            HStack {
                                Text(budgetAmount > 0 ? MoneyFormatter.formatCompactCurrency(budgetAmount, code: currencyCode) : "Optional")
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(budgetAmount > 0 ? Palette.ink : Palette.muted)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                            ForEach(CategoryStyle.colors) { option in
                                Button {
                                    selectedColorName = option.name
                                } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.white, lineWidth: selectedColorName == option.name ? 2.5 : 0)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.92))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Icon")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                            ForEach(CategoryStyle.icons, id: \.self) { icon in
                                let isSelected = selectedIcon == icon
                                Button {
                                    selectedIcon = icon
                                } label: {
                                    Image(systemName: icon)
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(isSelected ? Palette.paper : selectedColor)
                                        .frame(width: 42, height: 42)
                                        .background(
                                            isSelected ? selectedColor : selectedColor.opacity(0.16),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.92))
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle("New category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 16, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(
                            OnboardingCategoryDraft(
                                name: trimmedName,
                                icon: selectedIcon,
                                colorName: selectedColorName,
                                budget: budgetAmount,
                                isSelected: true
                            )
                        )
                        dismiss()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.accent)
                    .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $showingBudgetEntry) {
                BalanceEntrySheet(
                    balanceText: $budgetText,
                    currencySymbol: currencySymbol,
                    currencyCode: currencyCode,
                    title: "Monthly budget",
                    subtitle: trimmedName.isEmpty ? "Category budget" : trimmedName,
                    buttonTitle: "Set budget"
                )
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
    }
}

struct OnboardingAccountDraftSheet: View {
    let existing: OnboardingAccountDraft?
    let initialKind: String
    let currencyCode: String
    let onSave: (OnboardingAccountDraft) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: String
    @State private var balanceText: String
    @State private var colorName: String
    @State private var showingBalanceEntry = false
    @Namespace private var pickerNamespace

    init(
        existing: OnboardingAccountDraft? = nil,
        initialKind: String = "Bank",
        currencyCode: String,
        onSave: @escaping (OnboardingAccountDraft) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.existing = existing
        self.initialKind = initialKind
        self.currencyCode = currencyCode
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: existing?.name ?? "")
        _kind = State(initialValue: existing?.kind ?? initialKind)
        _balanceText = State(initialValue: existing.map { String($0.balance) } ?? "0")
        _colorName = State(initialValue: existing?.colorName ?? Self.defaultColor(for: existing?.kind ?? initialKind))
    }

    private static func defaultColor(for kind: String) -> String {
        switch kind {
        case "Cash": return "lime"
        case "E-wallet": return "coral"
        case "Credit": return "amber"
        default: return "blue"
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var balanceAmount: Int {
        MoneyFormatter.parseInt(balanceText)
    }

    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: colorName)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Type")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        SegmentedPillPicker(
                            options: ["Bank", "E-wallet", "Cash", "Credit"],
                            selection: kind,
                            namespace: pickerNamespace,
                            pillId: "onboardingAccountTypePill",
                            label: { $0 },
                            icon: { CategoryStyle.accountIcon(forKind: $0) },
                            activeTint: { _ in selectedColor },
                            onSelect: { newKind in
                                kind = newKind
                                if existing == nil {
                                    colorName = Self.defaultColor(for: newKind)
                                }
                            }
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        TextField(placeholderName, text: $name)
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(kind == "Credit" ? "Current owed" : "Starting balance")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button {
                            showingBalanceEntry = true
                        } label: {
                            HStack {
                                Text(MoneyFormatter.formatCompactCurrency(balanceAmount, code: currencyCode))
                                    .font(.cabin(size: 18, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    if let onDelete {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete account")
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.coral)
                                Spacer()
                            }
                            .padding(.vertical, 13)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle(existing == nil ? "New account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 16, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(
                            OnboardingAccountDraft(
                                id: existing?.id ?? UUID(),
                                name: trimmedName,
                                kind: kind,
                                balance: balanceAmount,
                                colorName: colorName
                            )
                        )
                        dismiss()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.accent)
                    .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $showingBalanceEntry) {
                BalanceEntrySheet(
                    balanceText: $balanceText,
                    currencySymbol: currencySymbol,
                    currencyCode: currencyCode,
                    title: kind == "Credit" ? "Current owed" : "Starting balance",
                    subtitle: trimmedName.isEmpty ? kind : trimmedName,
                    buttonTitle: "Set amount"
                )
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
    }

    private var placeholderName: String {
        switch kind {
        case "Bank": return "e.g. BCA"
        case "E-wallet": return "e.g. GoPay"
        case "Cash": return "e.g. Wallet"
        case "Credit": return "e.g. BCA Card"
        default: return "Account name"
        }
    }
}
