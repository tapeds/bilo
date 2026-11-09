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
    @State private var showingDeleteAlert = false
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
        if let wid = workspaceId ?? account?.workspaceId {
            return workspaces.first { $0.id == wid }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencySymbol: String {
        switch currencyCode {
        case "IDR": "Rp"
        case "JPY": "¥"
        default: "$"
        }
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var accountSymbol: String {
        switch kind {
        case "Cash": "banknote.fill"
        case "E-wallet": "wallet.pass.fill"
        case "Savings": "building.columns.fill"
        default: "creditcard.fill"
        }
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: colorName)
    }

    private func iconForKind(_ option: String) -> String {
        switch option {
        case "Cash": "banknote.fill"
        case "E-wallet": "wallet.pass.fill"
        case "Savings": "building.columns.fill"
        default: "creditcard.fill"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Type")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        HStack(spacing: 6) {
                            ForEach(["Bank", "E-wallet", "Cash"], id: \.self) { option in
                                Button {
                                    withAnimation(.biloSelection) {
                                        kind = option
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: iconForKind(option))
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(option)
                                            .font(.cabin(size: 14, weight: .semibold))
                                    }
                                    .foregroundStyle(kind == option ? .white : Palette.muted)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(
                                        ZStack {
                                            if kind == option {
                                                Capsule()
                                                    .fill(selectedColor.opacity(0.24))
                                                    .overlay(Capsule().stroke(selectedColor.opacity(0.7), lineWidth: 1.2))
                                                    .matchedGeometryEffect(id: "accountTypePill", in: pickerNamespace)
                                            }
                                        }
                                    )
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(5)
                        .background(Palette.card, in: Capsule())
                        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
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

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Current balance")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button { showingBalanceEntry = true } label: {
                            HStack(spacing: 10) {
                                Text(currencySymbol)
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                Text(Int(balanceText)?.formatted(.number.locale(Locale(identifier: "id_ID"))) ?? "0")
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .contentTransition(.numericText())
                                    .animation(.biloData, value: balanceText)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }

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
                        Button {
                            showingDeleteAlert = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                Text("Delete Account")
                            }
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Palette.coral.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.biloSpring(scale: 0.96))
                        .confirmationDialog(
                            "Delete '\(account.name)'?",
                            isPresented: $showingDeleteAlert,
                            titleVisibility: .visible
                        ) {
                            Button("Delete Account", role: .destructive) {
                                deleteAccount(account)
                            }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("This will remove the account. Past transactions will remain intact.")
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(account == nil ? "New account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(account == nil ? "Add" : "Save") {
                        saveAccount()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.system)
                    .disabled(trimmedName.isEmpty)
                    .accessibilityIdentifier("accountEditor.saveButton")
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(isPresented: $showingBalanceEntry) {
            BalanceEntrySheet(balanceText: $balanceText, currencySymbol: currencySymbol)
        }
    }

    private func saveAccount() {
        guard !trimmedName.isEmpty else { return }
        let targetBalance = Int(balanceText) ?? 0

        if let account {
            let oldName = account.name
            account.name = trimmedName
            account.kind = kind
            account.colorName = colorName
            if oldName != trimmedName {
                FinanceSyncCoordinator.cascadeAccountRename(from: oldName, to: trimmedName, in: modelContext)
            }
            FinanceSyncCoordinator.adjustAccountBalance(
                account: account,
                newBalance: targetBalance,
                workspaceId: targetWorkspace?.id,
                in: modelContext
            )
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
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private func deleteAccount(_ acc: FinanceAccount) {
        modelContext.delete(acc)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
