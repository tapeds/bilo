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
    @State private var installmentMonths: Int = 1
    @State private var installmentFeeText: String = "0"
    @State private var installmentMonthlyOverrideText: String = ""
    @State private var showingInstallmentFeeEntry = false
    @State private var showingInstallmentMonthlyEntry = false
    @State private var overspendPayload: OverspendPromptPayload? = nil
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @Namespace private var pickerNamespace

    init(workspaceId: UUID? = nil, draft: DraftExpense? = nil) {
        self.workspaceId = workspaceId
        self.draft = draft
        if let draft {
            _showingDetails = State(initialValue: true)
            _amount = State(initialValue: MoneyFormatter.formatEditableAmount(draft.amount))
            _kind = State(initialValue: draft.type)
            _account = State(initialValue: draft.accountName)
            _title = State(initialValue: "")
            _date = State(initialValue: draft.date)
        }
    }

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedFinanceCategories: [FinanceCategory] { savedFinanceCategories.scoped(to: targetWorkspace) }
    private var scopedAccounts: [FinanceAccount] { savedAccounts.scoped(to: targetWorkspace) }
    private var scopedTransactions: [FinanceTransaction] { transactions.scoped(to: targetWorkspace) }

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
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        return CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "wallet.pass.fill" }
        return CategoryStyle.accountIcon(forKind: acc.kind)
    }

    private var selectedAccountModel: FinanceAccount? {
        scopedAccounts.first(where: { $0.name == account })
    }

    private var isSelectedAccountCredit: Bool {
        kind == "Expense" && (selectedAccountModel?.isCreditAccount ?? false)
    }

    private var principalAmountValue: Double {
        Double(amount) ?? 0
    }

    private var resolvedInstallmentTotals: (total: Double, monthly: Double, fee: Double) {
        let principal = principalAmountValue
        let months = max(installmentMonths, 1)
        guard isSelectedAccountCredit && months > 1 else {
            return (principal, principal, 0)
        }
        let overrideMonthly = Double(MoneyFormatter.parseInt(installmentMonthlyOverrideText))
        if !installmentMonthlyOverrideText.isEmpty && overrideMonthly > 0 {
            let total = overrideMonthly * Double(months)
            let fee = max(total - principal, 0)
            return (total, overrideMonthly, fee)
        }
        let fee = Double(MoneyFormatter.parseInt(installmentFeeText))
        let total = principal + fee
        let monthly = (total / Double(months)).rounded()
        return (total, monthly, fee)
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
                    set: { amount = MoneyFormatter.formatEditableAmount($0) }
                ),
                transactionTitle: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? category : title,
                transactionDate: date,
                currencyCode: currencyCode,
                workspaceId: targetWorkspace?.id
            )
        }
        .sheet(isPresented: $showingInstallmentFeeEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: { installmentFeeText },
                    set: { newVal in
                        installmentFeeText = newVal
                        installmentMonthlyOverrideText = ""
                    }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
            )
        }
        .sheet(isPresented: $showingInstallmentMonthlyEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: {
                        installmentMonthlyOverrideText.isEmpty
                            ? String(resolvedInstallmentTotals.monthly.roundedInt)
                            : installmentMonthlyOverrideText
                    },
                    set: { newVal in
                        installmentMonthlyOverrideText = newVal
                        let monthly = Double(MoneyFormatter.parseInt(newVal))
                        let fee = max(monthly * Double(max(installmentMonths, 1)) - principalAmountValue, 0)
                        installmentFeeText = String(fee.roundedInt)
                    }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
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
                .accessibilityLabel("Amount: \(formattedAmount) \(currencyCode)")

            Spacer(minLength: 14)

            NumericKeypad(allowsDecimal: true) { key in
                withAnimation(.biloSelection) {
                    amount = NumericKeypad.applyKey(key, to: amount, allowsDecimal: true, maxDigits: 12)
                }
            }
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
        SegmentedPillPicker(
            options: ["Expense", "Income", "Transfer"],
            selection: kind,
            namespace: pickerNamespace,
            pillId: "addTxTypePill",
            label: { $0 },
            icon: { opt in
                switch opt {
                case "Income": return "arrow.down.left"
                case "Transfer": return "arrow.left.arrow.right"
                default: return "arrow.up.right"
                }
            },
            activeTint: { opt in
                switch opt {
                case "Income": return Palette.green
                case "Transfer": return Color(red: 0.40, green: 0.72, blue: 0.90)
                default: return Palette.coral
                }
            },
            onSelect: { kind = $0 }
        )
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
                        if isSelectedAccountCredit {
                            installmentField
                        }
                        splitField
                        if !isSelectedAccountCredit {
                            recurringField
                        }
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
        DatePickerCard(label: "Date", date: $date, displayedComponents: [.date, .hourAndMinute])
    }

    // MARK: - Installment Field (Credit / PayLater)

    private var installmentField: some View {
        let presets = [1, 3, 6, 12]
        let selectedPresetLabel: String = switch installmentMonths {
        case 1: "Full"
        case 3: "3x"
        case 6: "6x"
        case 12: "12x"
        default: "\(installmentMonths)x"
        }
        let totals = resolvedInstallmentTotals

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Installment")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if installmentMonths > 1 {
                    HStack(spacing: 10) {
                        Button {
                            if installmentMonths > 1 {
                                installmentMonths -= 1
                                installmentMonthlyOverrideText = ""
                            }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(.plain)

                        Text("\(installmentMonths) mo")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.yellow)

                        Button {
                            if installmentMonths < 36 {
                                installmentMonths += 1
                                installmentMonthlyOverrideText = ""
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SegmentedPillPicker(
                options: presets.map { $0 == 1 ? "Full" : "\($0)x" },
                selection: presets.contains(installmentMonths) ? selectedPresetLabel : nil,
                namespace: pickerNamespace,
                pillId: "addTxInstallmentPill",
                label: { $0 },
                activeTint: { _ in Palette.yellow },
                onSelect: { opt in
                    if opt == "Full" {
                        installmentMonths = 1
                        installmentFeeText = "0"
                        installmentMonthlyOverrideText = ""
                    } else if let n = Int(opt.dropLast()) {
                        installmentMonths = n
                        installmentMonthlyOverrideText = ""
                    }
                }
            )

            if installmentMonths > 1 {
                HStack(spacing: 10) {
                    AmountTriggerCard(
                        label: "Monthly payment",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(totals.monthly.roundedInt, code: currencyCode),
                        action: { showingInstallmentMonthlyEntry = true }
                    )

                    AmountTriggerCard(
                        label: "Fee / interest",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(totals.fee.roundedInt, code: currencyCode),
                        action: { showingInstallmentFeeEntry = true }
                    )
                }

                Text("\(installmentMonths)× \(MoneyFormatter.formatCurrency(totals.monthly.roundedInt, code: currencyCode))/mo · Total \(MoneyFormatter.formatCurrency(totals.total.roundedInt, code: currencyCode))")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    // MARK: - Split Field

    private var splitField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Split expense")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            SplitSummaryRow(
                draft: splitDraft,
                transactionTotal: Double(amount) ?? 0,
                currencyCode: currencyCode,
                action: { showingSplitSheet = true }
            )
        }
    }

    // MARK: - Recurring Field

    private var recurringField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recurring")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            SegmentedPillPicker(
                options: frequencyOptions,
                selection: recurringFrequency,
                namespace: pickerNamespace,
                pillId: "addTxRecurringPill",
                label: { $0 },
                activeTint: { _ in Palette.accent },
                onSelect: { opt in
                    recurringFrequency = (recurringFrequency == opt) ? nil : opt
                }
            )
        }
    }

    // MARK: - Category Picker

    private var categoryPicker: some View {
        CategoryPickerStrip(label: "Select category", items: categories, selectedName: $category)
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
        } else {
            transactionTitle = cleanedTitle.isEmpty ? category : cleanedTitle
            categoryToSave = category
        }

        // Check for monthly overspend if it's a cash-basis Expense (credit swipes hit budget on payoff)
        if kind == "Expense", !isSelectedAccountCredit, let targetCat = scopedFinanceCategories.first(where: { $0.name == categoryToSave }), targetCat.budget > 0 {
            let rule = WorkspaceManager.resolvedCycleRule(workspace: targetWorkspace, preferences: preferences.first)
            let cycleStart = FinanceMonthCycle.start(containing: date, rule: rule)
            let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, rule: rule)
            let cycleSummary = CycleSpendingSummary.compute(transactions: scopedTransactions, cycleStart: cycleStart, cycleEnd: nextCycle)

            let scopedShifts = budgetShifts.scoped(to: targetWorkspace)
            let cycleSpent = Double(cycleSummary.spentByCategory[categoryToSave] ?? 0)
            let effectiveBudget = WorkspaceSnapshot.effectiveBudget(
                for: targetCat,
                shifts: scopedShifts,
                cycleStartDate: cycleStart,
                cycleEndDate: nextCycle
            )

            let personalImpact = splitDraft.isActive
                ? ExpenseSplitCalculator.calculate(draft: splitDraft, transactionTotal: value).myShare
                : value
            let remainingAfterTx = Double(effectiveBudget) - cycleSpent - personalImpact

            if remainingAfterTx < 0 {
                let deficit = abs(remainingAfterTx).roundedInt
                var surplusList: [(category: FinanceCategory, availableSurplus: Int)] = []
                for other in scopedFinanceCategories where other.name != categoryToSave && other.budget > 0 {
                    let otherEffective = WorkspaceSnapshot.effectiveBudget(
                        for: other,
                        shifts: scopedShifts,
                        cycleStartDate: cycleStart,
                        cycleEndDate: nextCycle
                    )
                    let otherSpent = cycleSummary.spentByCategory[other.name] ?? 0
                    let otherRemaining = otherEffective - otherSpent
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
        let isCredit = isSelectedAccountCredit
        let totals = resolvedInstallmentTotals
        let finalAmount = (isCredit && installmentMonths > 1) ? totals.total : value

        let savedTransaction = FinanceTransaction(
            title: title,
            amount: finalAmount,
            type: kind,
            accountName: account,
            categoryName: categoryName,
            date: date,
            isRecurring: false,
            workspaceId: targetWorkspace?.id,
            isCreditCharge: isCredit,
            installmentMonths: (isCredit && installmentMonths > 1) ? installmentMonths : nil,
            installmentMonthlyAmount: (isCredit && installmentMonths > 1) ? totals.monthly : nil,
            installmentFee: (isCredit && installmentMonths > 1 && totals.fee > 0) ? totals.fee : nil
        )
        modelContext.insert(savedTransaction)

        if kind == "Expense" && splitDraft.isActive {
            ExpenseSplitService.upsertSplit(draft: splitDraft, for: savedTransaction, in: modelContext)
        }

        if let frequency = recurringFrequency, kind == "Expense", !isCredit {
            let bill = FinanceBill(
                title: title,
                amount: value.roundedInt,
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
        MoneyFormatter.formatAmountInput(amount, code: currencyCode)
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        RoundIconButton(symbol: symbol, label: label, action: action)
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
