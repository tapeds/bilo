import SwiftUI
import SwiftData

struct TransactionEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var savedFinanceCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let transaction: FinanceTransaction

    @State private var title: String
    @State private var amountText: String
    @State private var kind: String
    @State private var account: String
    @State private var targetAccount: String
    @State private var category: String
    @State private var note: String
    @State private var date: Date
    @State private var isRecurring: Bool
    @State private var showingDeleteAlert = false
    @State private var showingAmountEntry = false

    init(transaction: FinanceTransaction) {
        self.transaction = transaction
        _title = State(initialValue: transaction.title)
        _amountText = State(initialValue: String(format: "%.0f", transaction.amount))
        _kind = State(initialValue: transaction.type)
        _account = State(initialValue: transaction.accountName)
        _category = State(initialValue: transaction.categoryName)
        _note = State(initialValue: transaction.note)
        _date = State(initialValue: transaction.date)
        _isRecurring = State(initialValue: transaction.isRecurring)

        let target = FinanceSyncCoordinator.targetAccountName(for: transaction) ?? ""
        _targetAccount = State(initialValue: target)
    }

    private var targetWorkspace: FinanceWorkspace? {
        if let wid = transaction.workspaceId {
            return workspaces.first { $0.id == wid }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedFinanceCategories: [FinanceCategory] {
        savedFinanceCategories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedAccounts: [FinanceAccount] {
        savedAccounts.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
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

    private let fallbackExpenseCategories: [(name: String, icon: String, color: Color)] = [
        ("Food & dining", "fork.knife", Color(red: 0.91, green: 0.39, blue: 0.39)),
        ("Transport", "car.fill", Color(red: 0.23, green: 0.70, blue: 0.65)),
        ("Shopping", "bag.fill", Color(red: 0.22, green: 0.65, blue: 0.72)),
        ("Bills & Utilities", "bolt.fill", Color(red: 0.79, green: 0.67, blue: 0.32)),
        ("Subscriptions", "arrow.triangle.2.circlepath", Color(red: 0.67, green: 0.49, blue: 0.75)),
        ("Rent", "house.fill", Color(red: 0.35, green: 0.58, blue: 0.78)),
        ("Others", "ellipsis", Palette.muted)
    ]

    private let fallbackIncomeCategories: [(name: String, icon: String, color: Color)] = [
        ("Salary", "banknote.fill", Palette.green),
        ("Freelance", "laptopcomputer", Color(red: 0.35, green: 0.65, blue: 0.95)),
        ("Investments", "chart.line.uptrend.xyaxis", Color(red: 0.72, green: 0.58, blue: 0.92)),
        ("Gift", "gift.fill", Color(red: 0.95, green: 0.55, blue: 0.65)),
        ("Side hustle", "sparkles", Color(red: 0.94, green: 0.65, blue: 0.30)),
        ("Others", "ellipsis", Palette.muted)
    ]

    private var categories: [(name: String, icon: String, color: Color)] {
        if kind == "Income" {
            return fallbackIncomeCategories
        }
        if scopedFinanceCategories.isEmpty { return fallbackExpenseCategories }
        return scopedFinanceCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    private var amountValue: Double {
        Double(amountText.filter { $0.isNumber || $0 == "." }) ?? 0
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    typePicker

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Amount")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button { showingAmountEntry = true } label: {
                            HStack(spacing: 10) {
                                Text(currencySymbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                let amtVal = Int(Double(amountText) ?? 0)
                                Text(amtVal.formatted(.number.locale(Locale(identifier: "id_ID"))))
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 50)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    if kind == "Transfer" {
                        transferAccountsSection
                    } else {
                        accountPickerSection
                    }

                    if kind != "Transfer" {
                        categoryPickerSection
                        labeledField("Title / Merchant", icon: "building.2", placeholder: "e.g. Groceries, Coffee", text: $title)
                    }

                    dateSection
                    labeledField("Note", icon: "text.alignleft", placeholder: "Optional note", text: $note)

                    if kind != "Transfer" {
                        Toggle("Recurring monthly", isOn: $isRecurring)
                            .font(.system(size: 15, weight: .medium))
                            .tint(Palette.accent)
                            .padding(14)
                            .biloCard(cornerRadius: 14)
                    }

                    Button(action: saveChanges) {
                        Text("Save Changes")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.paper)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Palette.system, in: Capsule())
                    }
                    .buttonStyle(.biloSpring(scale: 0.96))
                    .disabled(amountValue <= 0)
                    .opacity(amountValue <= 0 ? 0.5 : 1)
                    .padding(.top, 4)

                    Button {
                        showingDeleteAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                            Text("Delete Transaction")
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.coral)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Palette.coral.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.biloSpring(scale: 0.96))
                    .confirmationDialog(
                        "Delete this transaction?",
                        isPresented: $showingDeleteAlert,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Transaction", role: .destructive) {
                            deleteTransaction()
                        }
                        Button("Cancel", role: .cancel) { }
                    } message: {
                        Text("This will remove the transaction and restore the account balance.")
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Edit Transaction")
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
        .sheet(isPresented: $showingAmountEntry) {
            BalanceEntrySheet(
                balanceText: $amountText,
                currencySymbol: currencySymbol,
                title: "Set amount",
                subtitle: "Transaction amount",
                buttonTitle: "Set amount"
            )
        }
    }

    private var typePicker: some View {
        HStack(spacing: 8) {
            ForEach(["Expense", "Income", "Transfer"], id: \.self) { opt in
                Button {
                    kind = opt
                    if opt == "Income" && category == "Food & dining" {
                        category = "Salary"
                    } else if opt == "Expense" && category == "Salary" {
                        category = scopedFinanceCategories.first?.name ?? "Food & dining"
                    }
                } label: {
                    Text(opt)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(kind == opt ? Palette.paper : Palette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(kind == opt ? Palette.system : Palette.card, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var accountPickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kind == "Income" ? "Deposit into" : "Paid from")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { accName in
                    Button(accName) { account = accName }
                }
            } label: {
                HStack {
                    Image(systemName: "creditcard")
                        .foregroundStyle(Palette.accent)
                    Text(account.isEmpty ? "Select account" : account)
                        .font(.system(size: 15, weight: .medium))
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

    private var transferAccountsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("From account")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.map(\.name), id: \.self) { accName in
                        Button(accName) { account = accName }
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.up.right.circle")
                            .foregroundStyle(Palette.coral)
                        Text(account)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 14).frame(height: 48).biloCard(cornerRadius: 14)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("To account")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.filter { $0.name != account }.map(\.name), id: \.self) { accName in
                        Button(accName) { targetAccount = accName }
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.down.left.circle")
                            .foregroundStyle(Palette.green)
                        Text(targetAccount.isEmpty ? "Select destination" : targetAccount)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 14).frame(height: 48).biloCard(cornerRadius: 14)
                }
            }
        }
    }

    private var categoryPickerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Category")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.name) { cat in
                        let isSelected = category == cat.name
                        Button {
                            category = cat.name
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: cat.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(isSelected ? Palette.paper : cat.color)
                                Text(cat.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isSelected ? Palette.paper : Palette.ink)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? Palette.system : Palette.card,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Date")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            HStack {
                Image(systemName: "calendar")
                    .foregroundStyle(Palette.accent)
                DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .tint(Palette.accent)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .biloCard(cornerRadius: 14)
        }
    }

    private func labeledField(_ title: String, icon: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundStyle(Palette.muted)
                TextField(placeholder, text: text)
                    .font(.system(size: 15, weight: .medium))
                    .tint(Palette.accent)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .biloCard(cornerRadius: 14)
        }
    }

    private func saveChanges() {
        guard amountValue > 0 else { return }

        // 1. Reverse old balance effect
        FinanceSyncCoordinator.reverseBalanceChange(for: transaction, in: modelContext)

        // 2. Update transaction properties
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        transaction.amount = amountValue
        transaction.type = kind
        transaction.accountName = account
        transaction.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        transaction.date = date
        transaction.isRecurring = (kind != "Transfer") ? isRecurring : false

        if kind == "Transfer" {
            transaction.title = "Transfer: \(account) ➔ \(targetAccount.isEmpty ? "Account" : targetAccount)"
            transaction.categoryName = "Transfer"
        } else {
            transaction.title = trimmedTitle.isEmpty ? category : trimmedTitle
            transaction.categoryName = category
        }

        // 3. Apply new balance effect
        FinanceSyncCoordinator.applyBalanceChange(for: transaction, in: modelContext)

        // If recurring was turned off, remove matching recurring bill
        if !isRecurring {
            let title = transaction.title
            let category = transaction.categoryName
            if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
                for b in bills where b.title == title && (b.categoryName == category || b.categoryName.isEmpty) {
                    modelContext.delete(b)
                }
            }
        }

        // 4. Save and sync
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private func deleteTransaction() {
        // 1. Reverse balance effect
        FinanceSyncCoordinator.reverseBalanceChange(for: transaction, in: modelContext)

        // 2. Remove matching recurring bill if this was recurring
        if transaction.isRecurring {
            let title = transaction.title
            let category = transaction.categoryName
            if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
                for b in bills where b.title == title && (b.categoryName == category || b.categoryName.isEmpty) {
                    modelContext.delete(b)
                }
            }
        }

        // 3. Delete model
        modelContext.delete(transaction)

        // 4. Save and sync
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
