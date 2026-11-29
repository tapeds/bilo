import SwiftUI
import SwiftData

struct AccountEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    private let account: FinanceAccount?
    var workspaceId: UUID? = nil

    @State private var name: String
    @State private var kind: String
    @State private var balanceText: String
    @State private var colorName: String
    @State private var showingBalanceEntry = false
    @Namespace private var pickerNamespace

    init(account: FinanceAccount? = nil, workspaceId: UUID? = nil) {
        self.account = account
        self.workspaceId = workspaceId ?? account?.workspaceId
        _name = State(initialValue: account?.name ?? "")
        _kind = State(initialValue: account?.kind ?? "Bank")
        _balanceText = State(initialValue: String(account?.balance ?? 0))
        _colorName = State(initialValue: account?.colorName ?? CategoryStyle.colors[0].name)
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: workspaceId ?? account?.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var accountSymbol: String {
        CategoryStyle.accountIcon(forKind: kind)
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
                            options: ["Bank", "E-wallet", "Cash"],
                            selection: kind,
                            namespace: pickerNamespace,
                            pillId: "accountTypePill",
                            label: { $0 },
                            icon: { CategoryStyle.accountIcon(forKind: $0) },
                            activeTint: { _ in selectedColor },
                            onSelect: { kind = $0 }
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Account name")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            Image(systemName: accountSymbol)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.muted)
                            TextField("e.g. Main bank", text: $name)
                                .font(.cabin(size: 15, weight: .medium))
                                .tint(Palette.accent)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .biloCard(cornerRadius: 14)
                    }

                    AmountTriggerCard(
                        label: "Current balance",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(MoneyFormatter.parseInt(balanceText), code: currencyCode),
                        action: { showingBalanceEntry = true }
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 14) {
                            ForEach(CategoryStyle.colors) { option in
                                Button {
                                    withAnimation(.biloSelection) {
                                        colorName = option.name
                                    }
                                } label: {
                                    Image(systemName: accountSymbol)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(option.color)
                                        .frame(width: 42, height: 42)
                                        .background(option.color.opacity(0.20), in: Circle())
                                        .overlay(Circle().stroke(Palette.ink.opacity(colorName == option.name ? 0.95 : 0), lineWidth: 2).padding(-3))
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.biloSpring(scale: 0.90))
                                .accessibilityLabel("\(option.label) account color")
                                .accessibilityAddTraits(colorName == option.name ? .isSelected : [])
                            }
                        }
                        .padding(14)
                        .biloCard(cornerRadius: 14)
                    }

                    Spacer(minLength: 0)

                    if let account {
                        DestructiveDeleteButton(
                            label: "Delete Account",
                            dialogTitle: "Delete '\(account.name)'?",
                            dialogMessage: "This will remove the account. Past transactions will remain intact.",
                            confirmLabel: "Delete Account"
                        ) {
                            deleteAccount(account)
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(account == nil ? "New account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: account == nil ? "Add" : "Save",
                saveDisabled: trimmedName.isEmpty,
                saveAccessibilityIdentifier: "accountEditor.saveButton",
                onCancel: { dismiss() },
                onSave: { saveAccount() }
            )
        }
        .foregroundStyle(Palette.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(isPresented: $showingBalanceEntry) {
            BalanceEntrySheet(balanceText: $balanceText, currencySymbol: currencySymbol, currencyCode: currencyCode)
        }
    }

    private func saveAccount() {
        guard !trimmedName.isEmpty else { return }
        let targetBalance = MoneyFormatter.parseInt(balanceText)

        if let account {
            let oldName = account.name
            account.name = trimmedName
            account.kind = kind
            account.colorName = colorName
            if oldName != trimmedName {
                FinanceSyncCoordinator.cascadeAccountRename(from: oldName, to: trimmedName, in: modelContext)
            }
            if account.balance != targetBalance {
                FinanceSyncCoordinator.adjustAccountBalance(
                    account: account,
                    newBalance: targetBalance,
                    workspaceId: targetWorkspace?.id,
                    in: modelContext
                )
            } else {
                FinanceSyncCoordinator.saveAndSync(modelContext)
            }
        } else {
            _ = FinanceSyncCoordinator.createAccount(
                name: trimmedName,
                kind: kind,
                initialBalance: targetBalance,
                colorName: colorName,
                workspaceId: targetWorkspace?.id,
                in: modelContext
            )
        }
        dismiss()
    }

    private func deleteAccount(_ acc: FinanceAccount) {
        modelContext.delete(acc)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
