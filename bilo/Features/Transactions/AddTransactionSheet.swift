import SwiftUI
import SwiftData

private struct OverspendPromptPayload: Identifiable {
    var id: String { "\(categoryName)-\(deficitAmount)-\(surplusCategories.count)" }
    let categoryName: String
    let deficitAmount: Int
    let surplusCategories: [(category: FinanceCategory, availableSurplus: Int)]
    let cycleStartDate: Date
}

struct AddTransactionSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var savedFinanceCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @Query private var transactions: [FinanceTransaction]
    @Query private var budgetShifts: [BudgetShift]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @Environment(\.dismiss) private var dismiss

    var workspaceId: UUID? = nil
    var draft: DraftExpense? = nil

    @State private var showingDetails = false
    @State private var amount = "0"
    @State private var kind = "Expense"
    @State private var account = ""
    @State private var targetAccount = ""
    @State private var category = "Food & dining"
    @State private var title = ""
    @State private var date = Date.now
    @State private var recurringFrequency: String? = nil
    @State private var overspendPayload: OverspendPromptPayload? = nil
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @Namespace private var pickerNamespace

    init(workspaceId: UUID? = nil, draft: DraftExpense? = nil) {
        self.workspaceId = workspaceId
        self.draft = draft
        if let draft {
            let amtString = draft.amount.truncatingRemainder(dividingBy: 1) == 0
                ? String(Int(draft.amount.rounded()))
                : String(draft.amount)
            _showingDetails = State(initialValue: true)
            _amount = State(initialValue: amtString)
            _kind = State(initialValue: draft.type)
            _account = State(initialValue: draft.accountName)
            _title = State(initialValue: "")
            _date = State(initialValue: draft.date)
        }
    }

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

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

    private var categories: [(name: String, icon: String, color: Color)] {
        if kind == "Income" {
            return CategoryStyle.fallbackIncomeCategories
        }
        if scopedFinanceCategories.isEmpty { return CategoryStyle.fallbackExpenseCategories }
        return scopedFinanceCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencySymbol: String {
        TodayWidgetFormatter.currencySymbol(for: currencyCode)
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        return CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "wallet.pass.fill" }
        return CategoryStyle.accountIcon(forKind: acc.kind)
    }

    var body: some View {
        ZStack {
            if showingDetails {
                detailsStep
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .trailing).combined(with: .opacity)
                        )
                    )
            } else {
                amountStep
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .leading).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        )
                    )
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(item: $overspendPayload) { payload in
            CoverOverspendSheet(
                categoryName: payload.categoryName,
                deficitAmount: payload.deficitAmount,
                currencyCode: currencyCode,
                surplusCategories: payload.surplusCategories,
                onCover: { shiftsToApply in
                    for item in shiftsToApply {
                        let shift = BudgetShift(
                            fromCategoryName: item.category.name,
                            toCategoryName: payload.categoryName,
                            amount: item.amount,
                            date: date,
                            cycleStartDate: payload.cycleStartDate,
                            workspaceId: targetWorkspace?.id
                        )
                        modelContext.insert(shift)
                    }
                    let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let txTitle = cleanedTitle.isEmpty ? payload.categoryName : cleanedTitle
                    let value = Double(amount) ?? 0.0
                    commitSave(title: txTitle, categoryName: payload.categoryName, value: value)
                },
                onSaveWithoutCovering: {
                    let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let txTitle = cleanedTitle.isEmpty ? payload.categoryName : cleanedTitle
                    let value = Double(amount) ?? 0.0
                    commitSave(title: txTitle, categoryName: payload.categoryName, value: value)
                },
                onCancel: {
                    // Canceled without saving
                }
            )
            .presentationDetents([.large])
            .presentationBackground(Palette.paper)
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingSplitSheet) {
            SplitEditorSheet(
                draft: $splitDraft,
                transactionTotal: Binding(
                    get: { Double(amount) ?? 0 },
                    set: { newVal in
                        if newVal.truncatingRemainder(dividingBy: 1) == 0 {
                            amount = String(Int(newVal.rounded()))
                        } else {
                            amount = String(format: "%.2f", newVal)
                        }
                    }
                ),
                transactionTitle: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? category : title,
                transactionDate: date,
                currencyCode: currencyCode,
                workspaceId: targetWorkspace?.id
            )
        }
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
                if !account.isEmpty,
                   let matched = scopedAccounts.first(where: {
                       $0.name.localizedCaseInsensitiveCompare(account) == .orderedSame ||
                       $0.name.localizedCaseInsensitiveContains(account) ||
                       account.localizedCaseInsensitiveContains($0.name)
                   }) {
                    account = matched.name
                } else {
                    account = scopedAccounts[0].name
                }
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

    private var isAmountValid: Bool {
        (Double(amount) ?? 0) > 0
    }

    // MARK: - Step 1: Amount & Keypad

    private var amountStep: some View {
        VStack(spacing: 0) {
            // Top bar
            HStack {
                if draft != nil {
                    roundButton("chevron.left", label: "Back") { showingDetails = true }
                } else {
                    roundButton("xmark", label: "Cancel") { dismiss() }
                }
                Spacer()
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
                .font(.cabin(size: 55, weight: .semibold))
                .tracking(-1.5)
                .lineLimit(1).minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .padding(.horizontal, 16)
                .accessibilityLabel("Amount: \(formattedAmount) rupiah")

            Spacer(minLength: 14)

            numberPad
                .padding(.horizontal, 16)

            Button {
                withAnimation(.biloStep) {
                    showingDetails = true
                }
            } label: {
                Text("Next")
                    .font(.cabin(size: 19, weight: .semibold))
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
            .disabled(!isAmountValid)
            .opacity(isAmountValid ? 1.0 : 0.45)
            .animation(.biloSelection, value: isAmountValid)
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
            withAnimation(.biloSelection) {
                kind = title
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.cabin(size: 14, weight: .semibold))
            }
            .foregroundStyle(kind == title ? .white : Palette.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                ZStack {
                    if kind == title {
                        Capsule()
                            .fill(tint.opacity(0.24))
                            .overlay(Capsule().stroke(tint.opacity(0.7), lineWidth: 1.2))
                            .matchedGeometryEffect(id: "addTxTypePill", in: pickerNamespace)
                    }
                }
            )
            .contentShape(Capsule())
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
                .font(.cabin(size: 16, weight: .medium))
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(tint.opacity(0.12), in: Capsule())
                .overlay(Capsule().stroke(tint.opacity(0.4), lineWidth: 1))
            }
            .accessibilityIdentifier("transaction.accountPicker")
        }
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
                roundButton("chevron.left", label: "Back") {
                    if draft != nil {
                        dismiss()
                    } else {
                        withAnimation(.biloStep) {
                            showingDetails = false
                        }
                    }
                }
                Spacer()
                if let draft {
                    Button {
                        withAnimation(.biloData) {
                            DraftExpenseStore.shared.removeDraft(id: draft.id)
                        }
                        dismiss()
                    } label: {
                        Image(systemName: "trash").font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Palette.coral)
                            .frame(width: 46, height: 46)
                            .biloCard(cornerRadius: 23, strokeOpacity: 0.18)
                    }
                    .buttonStyle(.biloSpring(scale: 0.92))
                    .accessibilityLabel("Discard draft")
                } else {
                    Color.clear.frame(width: 46, height: 46)
                }
            }
            .padding(.horizontal, 16).padding(.top, 14)

            Button {
                withAnimation(.biloStep) {
                    showingDetails = false
                }
            } label: {
                Text("\(currencySymbol) \(formattedAmount)")
                    .font(.cabin(size: 35, weight: .semibold))
                    .tracking(-0.8)
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .padding(.top, 20).padding(.bottom, 17)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if kind == "Transfer" {
                        transferAccountsCard
                        dateField
                    } else if kind == "Income" {
                        categoryPicker
                        labeledField("From where", icon: "arrow.down.left.circle", placeholder: "e.g. Salary, Client, Freelance", text: $title)
                        depositAccountCard
                        dateField
                    } else {
                        categoryPicker
                        labeledField("Title", icon: "building.2", placeholder: "Optional", text: $title)
                        dateField
                        splitField
                        recurringField
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 18)
            }

            Button { saveTransaction() } label: {
                Text("Save").font(.cabin(size: 18, weight: .semibold)).foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Palette.system, in: Capsule())
                    .overlay(Capsule().stroke(Palette.system.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 18)
            .background(Palette.paper)
        }
    }

    // MARK: - Income Deposit Account Card

    private var depositAccountCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Deposit into")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { value in
                    Button(value) { account = value }
                }
            } label: {
                let tint = accountTint(for: account)
                HStack(spacing: 10) {
                    Image(systemName: accountIcon(for: account))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(account.isEmpty ? "Select account" : account)
                        .font(.cabin(size: 15, weight: .medium))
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

    // MARK: - Transfer Accounts Card

    private var transferAccountsCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("From account")
                    .font(.cabin(size: 13, weight: .semibold))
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
                    let tint = accountTint(for: account)
                    HStack(spacing: 10) {
                        Image(systemName: accountIcon(for: account))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(account.isEmpty ? "Select account" : account)
                            .font(.cabin(size: 15, weight: .medium))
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

            VStack(alignment: .leading, spacing: 6) {
                Text("To account")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.filter { $0.name != account }.map(\.name), id: \.self) { acc in
                        Button(acc) { targetAccount = acc }
                    }
                } label: {
                    let tint = targetAccount.isEmpty ? Palette.muted : accountTint(for: targetAccount)
                    HStack(spacing: 10) {
                        Image(systemName: targetAccount.isEmpty ? "creditcard.fill" : accountIcon(for: targetAccount))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(targetAccount.isEmpty ? "Select destination" : targetAccount)
                            .font(.cabin(size: 15, weight: .medium))
                            .foregroundStyle(targetAccount.isEmpty ? Palette.muted : Palette.ink)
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
    }

    // MARK: - Date Field

    private var dateField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Date")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            HStack(spacing: 10) {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.accent)
                DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(Palette.accent)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .biloCard(cornerRadius: 14)
        }
    }

    // MARK: - Split Field

    private var splitField: some View {
        let totalVal = Double(amount) ?? 0
        let calc = ExpenseSplitCalculator.calculate(draft: splitDraft, transactionTotal: totalVal)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Split expense")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Button {
                showingSplitSheet = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: splitDraft.isActive ? "person.2.fill" : "person.2")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(splitDraft.isActive ? Palette.yellow : Palette.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        if splitDraft.isActive {
                            Text("Split with \(splitDraft.participants.count) \(splitDraft.participants.count == 1 ? "person" : "people")")
                                .font(.cabin(size: 15, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                            Text("My share: \(TodayWidgetFormatter.formatCurrency(Int(calc.myShare.rounded()), code: currencyCode)) · Owed: \(TodayWidgetFormatter.formatCurrency(Int(calc.totalOthersShare.rounded()), code: currencyCode))")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.yellow)
                        } else {
                            Text("Split with others")
                                .font(.cabin(size: 15, weight: .medium))
                                .foregroundStyle(Palette.ink)
                            Text("Equal, custom, or itemized with tax")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .biloCard(cornerRadius: 14)
            }
            .buttonStyle(.biloSpring(scale: 0.98))
        }
    }

    // MARK: - Recurring Field

    private var recurringField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recurring")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            HStack(spacing: 6) {
                ForEach(frequencyOptions, id: \.self) { opt in
                    Button {
                        withAnimation(.biloSelection) {
                            if recurringFrequency == opt {
                                recurringFrequency = nil
                            } else {
                                recurringFrequency = opt
                            }
                        }
                    } label: {
                        Text(opt)
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(recurringFrequency == opt ? .white : Palette.muted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(
                                ZStack {
                                    if recurringFrequency == opt {
                                        Capsule()
                                            .fill(Palette.accent.opacity(0.24))
                                            .overlay(Capsule().stroke(Palette.accent.opacity(0.7), lineWidth: 1.2))
                                            .matchedGeometryEffect(id: "addTxRecurringPill", in: pickerNamespace)
                                            .transition(.opacity.combined(with: .scale(scale: 0.95)))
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
    }

    // MARK: - Category Picker

    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Select category")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(categories.indices, id: \.self) { index in categoryButton(categories[index]) }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
            }
        }
    }

    private func categoryButton(_ item: (name: String, icon: String, color: Color)) -> some View {
        CategoryOptionButton(item: item, isSelected: category == item.name) {
            withAnimation(.biloSelection) {
                category = item.name
            }
        }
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
                            Text(key).font(.cabin(size: 29, weight: .medium))
                        }
                    }
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity).frame(height: 57)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.biloSpring(scale: 0.94))
                .accessibilityLabel(key == "delete.left" ? "Delete last digit" : key == "." ? "Decimal point" : key)
            }
        }
    }

    private func enterKey(_ key: String) {
        withAnimation(.biloSelection) {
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
    }

    // MARK: - Save Transaction

    private func saveTransaction() {
        guard let value = Double(amount), value > 0 else { return }
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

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

        // Check for monthly overspend if it's an Expense
        if kind == "Expense", let targetCat = scopedFinanceCategories.first(where: { $0.name == categoryToSave }), targetCat.budget > 0 {
            let fallbackStartDay = preferences.first?.cycleStartDay ?? 1
            let rule = targetWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
            let cycleStart = FinanceMonthCycle.start(containing: date, rule: rule)
            let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, rule: rule)

            var cycleSpent = 0.0
            for tx in transactions where tx.isRegularExpense && tx.categoryName == categoryToSave && tx.date >= cycleStart && tx.date < nextCycle {
                cycleSpent += tx.effectivePersonalAmount
            }

            let effectiveBudget = BudgetShiftCalculator.effectiveBudget(
                for: targetCat,
                shifts: budgetShifts,
                cycleStartDate: cycleStart,
                cycleEndDate: nextCycle
            )

            let personalImpact = splitDraft.isActive
                ? ExpenseSplitCalculator.calculate(draft: splitDraft, transactionTotal: value).myShare
                : value
            let remainingBeforeTx = Double(effectiveBudget) - cycleSpent
            let remainingAfterTx = remainingBeforeTx - personalImpact

            if remainingAfterTx < 0 {
                let deficit = Int(abs(remainingAfterTx).rounded())
                var surplusList: [(category: FinanceCategory, availableSurplus: Int)] = []
                for other in scopedFinanceCategories where other.name != categoryToSave && other.budget > 0 {
                    let otherEffective = BudgetShiftCalculator.effectiveBudget(
                        for: other,
                        shifts: budgetShifts,
                        cycleStartDate: cycleStart,
                        cycleEndDate: nextCycle
                    )
                    var otherSpent = 0.0
                    for tx in transactions where tx.isRegularExpense && tx.categoryName == other.name && tx.date >= cycleStart && tx.date < nextCycle {
                        otherSpent += tx.effectivePersonalAmount
                    }
                    let otherRemaining = Int((Double(otherEffective) - otherSpent).rounded())
                    if otherRemaining > 0 {
                        surplusList.append((category: other, availableSurplus: otherRemaining))
                    }
                }
                surplusList.sort { $0.availableSurplus > $1.availableSurplus }

                overspendPayload = OverspendPromptPayload(
                    categoryName: categoryToSave,
                    deficitAmount: deficit,
                    surplusCategories: surplusList,
                    cycleStartDate: cycleStart
                )
                return
            }
        }

        commitSave(title: transactionTitle, categoryName: categoryToSave, value: value)
    }

    private func commitSave(title: String, categoryName: String, value: Double) {
        let savedTransaction = FinanceTransaction(
            title: title,
            amount: value,
            type: kind,
            accountName: account,
            categoryName: categoryName,
            date: date,
            isRecurring: false,
            workspaceId: targetWorkspace?.id
        )
        modelContext.insert(savedTransaction)

        if kind == "Expense" && splitDraft.isActive {
            ExpenseSplitService.upsertSplit(draft: splitDraft, for: savedTransaction, in: modelContext)
        }

        if let frequency = recurringFrequency, kind == "Expense" {
            let bill = FinanceBill(
                title: title,
                amount: Int(value.rounded()),
                dueDate: date,
                frequency: frequency,
                categoryName: categoryName,
                accountName: account,
                workspaceId: targetWorkspace?.id
            )
            modelContext.insert(bill)
        }

        FinanceSyncCoordinator.applyBalanceChange(for: savedTransaction, accounts: scopedAccounts, in: modelContext)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        if let draft {
            DraftExpenseStore.shared.removeDraft(id: draft.id)
        }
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
                TextField(placeholder, text: text)
                    .font(.cabin(size: 15, weight: .medium))
                    .tint(Palette.accent)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .biloCard(cornerRadius: 14)
        }
    }
}
