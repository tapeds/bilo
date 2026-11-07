import SwiftUI
import SwiftData

struct AddTransactionSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var savedFinanceCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @Environment(\.dismiss) private var dismiss

    var workspaceId: UUID? = nil

    @State private var showingDetails = false
    @State private var amount = "0"
    @State private var kind = "Expense"
    @State private var account = ""
    @State private var targetAccount = ""
    @State private var category = "Food & dining"
    @State private var merchant = ""
    @State private var note = ""
    @State private var date = Date.now
    @State private var isRecurring = false
    @State private var isSplit = false

    private var targetWorkspace: FinanceWorkspace? {
        if let workspaceId {
            return workspaces.first { $0.id == workspaceId }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedFinanceCategories: [FinanceCategory] {
        savedFinanceCategories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedAccounts: [FinanceAccount] {
        savedAccounts.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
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

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencySymbol: String {
        switch currencyCode { case "IDR": return "Rp"; case "JPY": return "¥"; default: return "$" }
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        if let colorName = acc.colorName { return CategoryStyle.color(named: colorName) }
        switch acc.kind {
        case "Cash": return Palette.lime
        case "E-wallet": return Palette.coral
        case "Savings": return Palette.green
        default: return Palette.system
        }
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "wallet.pass.fill" }
        switch acc.kind {
        case "Cash": return "banknote.fill"
        case "E-wallet": return "wallet.pass.fill"
        case "Savings": return "building.columns.fill"
        default: return "creditcard.fill"
        }
    }

    var body: some View {
        Group {
            if showingDetails {
                detailsStep
            } else {
                amountStep
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .onAppear {
            setupInitialAccounts()
            setupInitialCategory()
        }
        .onChange(of: scopedAccounts.map(\.name)) { _, names in
            if let firstAccount = names.first, !names.contains(account) {
                account = firstAccount
            }
            if targetAccount.isEmpty || targetAccount == account {
                targetAccount = names.first(where: { $0 != account }) ?? ""
            }
        }
        .onChange(of: account) { _, newAccount in
            if targetAccount == newAccount {
                targetAccount = scopedAccounts.first(where: { $0.name != newAccount })?.name ?? ""
            }
        }
        .onChange(of: kind) { _, newKind in
            if newKind == "Income" {
                if category == "Food & dining" || category == "Transfer" {
                    category = "Salary"
                }
            } else if newKind == "Expense" {
                if category == "Salary" || category == "Transfer" {
                    category = scopedFinanceCategories.first?.name ?? "Food & dining"
                }
            }
        }
    }

    private func setupInitialAccounts() {
        if !scopedAccounts.isEmpty {
            if !scopedAccounts.contains(where: { $0.name == account }) {
                account = scopedAccounts[0].name
            }
            if targetAccount.isEmpty || targetAccount == account {
                targetAccount = scopedAccounts.first(where: { $0.name != account })?.name ?? ""
            }
        }
    }

    private func setupInitialCategory() {
        if kind == "Income" {
            category = "Salary"
        } else if !scopedFinanceCategories.isEmpty && !scopedFinanceCategories.contains(where: { $0.name == category }) {
            category = scopedFinanceCategories[0].name
        }
    }

    // MARK: - Step 1: Amount & Keypad

    private var amountStep: some View {
        VStack(spacing: 0) {
            // Minimal top bar with Close button
            HStack {
                Spacer()
                roundButton("xmark", label: "Close") { dismiss() }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            // Segmented picker right below the header
            transactionTypePicker
                .padding(.horizontal, 16)
                .padding(.top, 10)

            // Account selector
            accountSelectorPill
                .padding(.top, 16)

            Spacer(minLength: 14)

            Text("\(currencySymbol) \(formattedAmount)")
                .font(.system(size: 55, weight: .semibold, design: .rounded))
                .tracking(-1.5)
                .lineLimit(1).minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .padding(.horizontal, 16)
                .accessibilityLabel("Amount: \(formattedAmount) rupiah")

            Spacer(minLength: 14)

            numberPad
                .padding(.horizontal, 16)

            Button { showingDetails = true } label: {
                Text("Next")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 56)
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
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 20)
        }
    }

    // MARK: - Segmented Picker

    private var transactionTypePicker: some View {
        HStack(spacing: 6) {
            typeTabButton("Expense", icon: "arrow.up.right", tint: Palette.coral)
            typeTabButton("Income", icon: "arrow.down.left", tint: Palette.green)
            typeTabButton("Transfer", icon: "arrow.left.arrow.right", tint: Color(red: 0.40, green: 0.72, blue: 0.90))
        }
        .padding(5)
        .background(Palette.card, in: Capsule())
        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
    }

    private func typeTabButton(_ title: String, icon: String, tint: Color) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                kind = title
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(kind == title ? .white : Palette.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                Group {
                    if kind == title {
                        Capsule()
                            .fill(tint.opacity(0.24))
                            .overlay(Capsule().stroke(tint.opacity(0.7), lineWidth: 1.2))
                    } else {
                        Color.clear
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Account Selector Pill

    @ViewBuilder
    private var accountSelectorPill: some View {
        if !scopedAccounts.isEmpty {
            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { value in
                    Button(value) { account = value }
                }
            } label: {
                let tint = accountTint(for: account)
                HStack(spacing: 8) {
                    Image(systemName: accountIcon(for: account))
                        .foregroundStyle(tint)
                    Text(accountPillLabel)
                        .foregroundStyle(Palette.ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .font(.system(size: 16, weight: .medium))
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(tint.opacity(0.12), in: Capsule())
                .overlay(Capsule().stroke(tint.opacity(0.4), lineWidth: 1))
            }
            .accessibilityIdentifier("transaction.accountPicker")
        }
    }

    private var accountPillIcon: String {
        accountIcon(for: account)
    }

    private var accountPillTint: Color {
        accountTint(for: account)
    }

    private var accountPillLabel: String {
        switch kind {
        case "Income": "Deposit into: \(account)"
        case "Transfer": "From: \(account)"
        default: account
        }
    }

    // MARK: - Step 2: Details

    private var detailsStep: some View {
        VStack(spacing: 0) {
            HStack {
                roundButton("chevron.left", label: "Back") { showingDetails = false }
                Spacer()
                if kind != "Transfer" {
                    Button { isRecurring.toggle() } label: {
                        Label(isRecurring ? "Recurring" : "Make recurring", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.ink)
                            .padding(.horizontal, 13).padding(.vertical, 10)
                            .background(Palette.card, in: Capsule())
                    }
                }
                Spacer()
                roundButton("xmark", label: "Close") { dismiss() }
            }
            .padding(.horizontal, 16).padding(.top, 14)

            Text("\(currencySymbol) \(formattedAmount)")
                .font(.system(size: 35, weight: .semibold, design: .rounded))
                .tracking(-0.8).padding(.top, 20).padding(.bottom, 17)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 19) {
                    if kind == "Transfer" {
                        transferAccountsCard
                        labeledField("Note", icon: "text.alignleft", placeholder: "Optional", text: $note)
                        dateField
                    } else if kind == "Income" {
                        depositAccountCard
                        labeledField("From where", icon: "arrow.down.left.circle", placeholder: "e.g. Salary, Client, Freelance", text: $merchant)

                        Text("Select category").font(.system(size: 18, weight: .semibold))
                        categoryPicker

                        labeledField("Note", icon: "text.alignleft", placeholder: "Optional", text: $note)
                        dateField
                    } else {
                        Text("Select category").font(.system(size: 18, weight: .semibold))
                        categoryPicker

                        labeledField("Merchant name", icon: "building.2", placeholder: "Optional", text: $merchant)
                        labeledField("Note", icon: "text.alignleft", placeholder: "Optional", text: $note)
                        dateField
                        splitToggle
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 18)
            }

            Button { saveTransaction() } label: {
                Text("Save").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Palette.system, in: Capsule())
                    .overlay(Capsule().stroke(Palette.system.opacity(0.55), lineWidth: 1))
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 18)
            .background(Palette.paper)
        }
    }

    // MARK: - Income Deposit Account Card

    private var depositAccountCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Deposit into")
                .font(.system(size: 17, weight: .semibold))
            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { value in
                    Button(value) { account = value }
                }
            } label: {
                let tint = accountTint(for: account)
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(tint.opacity(0.18))
                            .overlay(Circle().stroke(tint.opacity(0.35), lineWidth: 1))
                            .frame(width: 40, height: 40)
                        Image(systemName: accountIcon(for: account))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(account)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .biloCard(cornerRadius: 15)
            }
        }
    }

    // MARK: - Transfer Accounts Card

    private var transferAccountsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Accounts")
                .font(.system(size: 17, weight: .semibold))

            HStack(spacing: 12) {
                // From account
                VStack(alignment: .leading, spacing: 6) {
                    Text("From")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Menu {
                        ForEach(scopedAccounts.map(\.name), id: \.self) { acc in
                            Button(acc) {
                                account = acc
                                if targetAccount == acc {
                                    targetAccount = scopedAccounts.first(where: { $0.name != acc })?.name ?? ""
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(account)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Palette.cardElevated, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(maxWidth: .infinity)

                Image(systemName: "arrow.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(red: 0.40, green: 0.72, blue: 0.90))
                    .padding(.top, 18)

                // To account
                VStack(alignment: .leading, spacing: 6) {
                    Text("To")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Menu {
                        ForEach(scopedAccounts.filter { $0.name != account }.map(\.name), id: \.self) { acc in
                            Button(acc) { targetAccount = acc }
                        }
                    } label: {
                        HStack {
                            Text(targetAccount.isEmpty ? "Select" : targetAccount)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(targetAccount.isEmpty ? Palette.muted : Palette.ink)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Palette.cardElevated, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(14)
            .biloCard(cornerRadius: 16)
        }
    }

    // MARK: - Date & Split Fields

    private var dateField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Date").font(.system(size: 17, weight: .semibold))
            HStack(spacing: 11) {
                Image(systemName: "calendar").font(.system(size: 17)).foregroundStyle(Palette.muted)
                DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden().datePickerStyle(.compact).tint(Palette.accent)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
    }

    private var splitToggle: some View {
        Button { isSplit.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.2").foregroundStyle(Palette.muted)
                Text(isSplit ? "Split enabled" : "Split this expense").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink)
                Spacer()
                Image(systemName: isSplit ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundStyle(isSplit ? Palette.accent : Palette.muted)
            }
            .padding(14).background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - Category Picker

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 13) {
                ForEach(categories.indices, id: \.self) { index in categoryButton(categories[index]) }
            }
        }
    }

    private func categoryButton(_ item: (name: String, icon: String, color: Color)) -> some View {
        let isSelected = category == item.name
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                category = item.name
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: [item.color, item.color.opacity(0.88)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [item.color.opacity(0.24), item.color.opacity(0.12)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : item.color.opacity(0.25),
                                    lineWidth: 1
                                )
                        )
                        .frame(width: 52, height: 52)

                    Image(systemName: item.icon)
                        .font(.system(size: 20, weight: isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? .white : item.color)
                }

                Text(item.name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                    .lineLimit(1)
                    .frame(width: 76)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Number Pad

    private var numberPad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "delete.left"]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 9) {
            ForEach(keys, id: \.self) { key in
                Button { enterKey(key) } label: {
                    Group {
                        if key == "delete.left" {
                            Image(systemName: "delete.left").font(.system(size: 23, weight: .medium))
                        } else {
                            Text(key).font(.system(size: 29, weight: .medium, design: .rounded))
                        }
                    }
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity).frame(height: 57)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(key == "delete.left" ? "Delete last digit" : key == "." ? "Decimal point" : key)
            }
        }
    }

    private func enterKey(_ key: String) {
        if key == "delete.left" {
            if amount.count > 1 { amount.removeLast() } else { amount = "0" }
        } else if key == "." {
            if !amount.contains(".") { amount += "." }
        } else if amount == "0" {
            amount = key
        } else if amount.count < 12 {
            amount += key
        }
    }

    // MARK: - Save Transaction

    private func saveTransaction() {
        guard let value = Double(amount), value > 0 else { return }
        let cleanedTitle = merchant.trimmingCharacters(in: .whitespacesAndNewlines)

        let transactionTitle: String
        let categoryToSave: String

        if kind == "Transfer" {
            transactionTitle = "Transfer: \(account) ➔ \(targetAccount.isEmpty ? "Account" : targetAccount)"
            categoryToSave = "Transfer"
        } else if kind == "Income" {
            transactionTitle = cleanedTitle.isEmpty ? category : cleanedTitle
            categoryToSave = category
        } else {
            transactionTitle = cleanedTitle.isEmpty ? category : cleanedTitle
            categoryToSave = category
        }

        let savedTransaction = FinanceTransaction(
            title: transactionTitle,
            amount: value,
            type: kind,
            accountName: account,
            categoryName: categoryToSave,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            isRecurring: false,
            isSplit: (kind == "Expense") ? isSplit : false,
            workspaceId: targetWorkspace?.id
        )
        modelContext.insert(savedTransaction)

        if isRecurring && kind != "Transfer" {
            let bill = FinanceBill(
                title: transactionTitle,
                amount: Int(value.rounded()),
                dueDate: date,
                frequency: "Monthly",
                categoryName: categoryToSave,
                accountName: account,
                workspaceId: targetWorkspace?.id
            )
            modelContext.insert(bill)
        }

        if kind == "Expense", let savedAccount = scopedAccounts.first(where: { $0.name == account }) {
            savedAccount.balance -= Int(value.rounded())
        } else if kind == "Income", let savedAccount = scopedAccounts.first(where: { $0.name == account }) {
            savedAccount.balance += Int(value.rounded())
        } else if kind == "Transfer" {
            if let fromAcc = scopedAccounts.first(where: { $0.name == account }) {
                fromAcc.balance -= Int(value.rounded())
            }
            if let toAcc = scopedAccounts.first(where: { $0.name == targetAccount }) {
                toAcc.balance += Int(value.rounded())
            }
        }

        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private var formattedAmount: String {
        let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = whole.formatted(.number.locale(Locale(identifier: "id_ID")))
        return parts.count > 1 ? "\(grouped),\(parts[1])" : grouped
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 46, height: 46)
                .biloCard(cornerRadius: 23, strokeOpacity: 0.18)
        }
        .buttonStyle(.biloSpring(scale: 0.92))
        .accessibilityLabel(label)
    }

    private func labeledField(_ title: String, icon: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 17, weight: .semibold))
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Palette.muted)
                TextField(placeholder, text: text).font(.system(size: 16)).tint(Palette.accent)
            }
            .padding(.horizontal, 14).padding(.vertical, 15)
            .biloCard(cornerRadius: 15)
        }
    }
}
