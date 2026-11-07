import SwiftUI
import SwiftData

struct AccountEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [FinancePreferences]
    private let account: FinanceAccount?
    @State private var name: String
    @State private var kind: String
    @State private var balanceText: String
    @State private var colorName: String
    @State private var showingBalanceEntry = false

    init(account: FinanceAccount? = nil) {
        self.account = account
        _name = State(initialValue: account?.name ?? "")
        _kind = State(initialValue: account?.kind ?? "Bank")
        _balanceText = State(initialValue: String(account?.balance ?? 0))
        _colorName = State(initialValue: account?.colorName ?? CategoryStyle.colors[0].name)
    }

    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }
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

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Type")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    HStack(spacing: 8) {
                        ForEach(["Bank", "E-wallet", "Cash"], id: \.self) { option in
                            Button { kind = option } label: {
                                Text(option)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(kind == option ? Palette.paper : Palette.ink)
                                    .frame(maxWidth: .infinity).frame(height: 44)
                                    .background(kind == option ? Palette.system : Palette.card, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Account name")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    TextField("e.g. Main bank", text: $name)
                        .font(.system(size: 18, weight: .medium))
                        .padding(.horizontal, 14).frame(height: 50)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Current balance")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    Button { showingBalanceEntry = true } label: {
                        HStack(spacing: 10) {
                            Text(currencySymbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.muted)
                            Text(Int(balanceText)?.formatted(.number.locale(Locale(identifier: "id_ID"))) ?? "0")
                                .font(.system(size: 18, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 14).frame(height: 50)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Color")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 14) {
                        ForEach(CategoryStyle.colors) { option in
                            Button { colorName = option.name } label: {
                                Image(systemName: accountSymbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(option.color)
                                    .frame(width: 42, height: 42)
                                    .background(option.color.opacity(0.20), in: Circle())
                                    .overlay(Circle().stroke(Palette.ink.opacity(colorName == option.name ? 0.95 : 0), lineWidth: 2).padding(-3))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(option.label) account color")
                            .accessibilityAddTraits(colorName == option.name ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 8)
                }

                Spacer(minLength: 0)

                Button {
                    if let account {
                        account.name = trimmedName
                        account.kind = kind
                        account.balance = Int(balanceText) ?? 0
                        account.colorName = colorName
                    } else {
                        modelContext.insert(FinanceAccount(name: trimmedName, kind: kind, balance: Int(balanceText) ?? 0, colorName: colorName))
                    }
                    dismiss()
                } label: {
                    Text(account == nil ? "Add account" : "Save changes")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(Palette.system, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(trimmedName.isEmpty)
                .opacity(trimmedName.isEmpty ? 0.55 : 1)
            }
            .padding(22)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(account == nil ? "Add account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() }.foregroundStyle(Palette.ink) } }
        }
        .foregroundStyle(Palette.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(isPresented: $showingBalanceEntry) {
            BalanceEntrySheet(balanceText: $balanceText, currencySymbol: currencySymbol)
        }
    }
}
