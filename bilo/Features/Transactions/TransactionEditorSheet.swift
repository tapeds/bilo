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
    @State private var date: Date
    @State private var recurringFrequency: String?
    @State private var didResolveInitialFrequency = false
    @State private var showingDeleteAlert = false
    @State private var showingAmountEntry = false
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @State private var didLoadSplit = false
    @Namespace private var pickerNamespace

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

    init(transaction: FinanceTransaction) {
        self.transaction = transaction
        _title = State(initialValue: transaction.title)
        _amountText = State(initialValue: String(format: "%.0f", transaction.amount))
        _kind = State(initialValue: transaction.type)
        _account = State(initialValue: transaction.accountName)
        _category = State(initialValue: transaction.categoryName)
        _date = State(initialValue: transaction.date)
        _recurringFrequency = State(initialValue: transaction.isRecurring ? "Monthly" : nil)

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
        TodayWidgetFormatter.currencySymbol(for: currencyCode)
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

    private var amountValue: Double {
        Double(amountText.filter { $0.isNumber || $0 == "." }) ?? 0
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        return CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "creditcard.fill" }
        return CategoryStyle.accountIcon(forKind: acc.kind)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if kind != "Reimbursement" {
                        typePicker
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Amount")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button { showingAmountEntry = true } label: {
                            HStack(spacing: 10) {
                                Text(currencySymbol)
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                let amtVal = Int(Double(amountText) ?? 0)
                                Text(amtVal.formatted(.number.locale(Locale(identifier: "id_ID"))))
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .contentTransition(.numericText())
                                    .animation(.biloData, value: amtVal)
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

                    if kind != "Transfer" && kind != "Reimbursement" {
                        categoryPickerSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        labeledField(
                            kind == "Income" ? "From where" : "Title",
                            icon: kind == "Income" ? "arrow.down.left.circle" : "building.2",
                            placeholder: kind == "Income" ? "e.g. Salary, Client, Freelance" : "e.g. Groceries, Coffee",
                            text: $title
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else if kind == "Reimbursement" {
                        labeledField(
                            "Title",
                            icon: "person.2.fill",
                            placeholder: "Repayment note",
                            text: $title
                        )
                    }

                    if kind == "Transfer" {
                        transferAccountsSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else {
                        accountPickerSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    dateSection

                    if kind == "Expense" {
                        splitSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        recurringSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    Button {
                        showingDeleteAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                            Text("Delete Transaction")
                        }
                        .font(.cabin(size: 15, weight: .semibold))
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
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveChanges() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(amountValue <= 0 ? Palette.muted : Palette.system)
                        .disabled(amountValue <= 0)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .onAppear {
            resolveInitialFrequencyIfNeeded()
            if !didLoadSplit {
                didLoadSplit = true
                if let existing = ExpenseSplitService.fetchSplit(id: transaction.splitId, in: modelContext) {
                    splitDraft = ExpenseSplitDraft(from: existing)
                }
            }
        }
        .sheet(isPresented: $showingSplitSheet) {
            SplitEditorSheet(
                draft: $splitDraft,
                transactionTotal: Binding(
                    get: { amountValue },
                    set: { newVal in
                        if newVal.truncatingRemainder(dividingBy: 1) == 0 {
                            amountText = String(Int(newVal.rounded()))
                        } else {
                            amountText = String(format: "%.2f", newVal)
                        }
                    }
                ),
                transactionTitle: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? category : title,
                transactionDate: date,
                currencyCode: currencyCode,
                workspaceId: transaction.workspaceId ?? targetWorkspace?.id
            )
        }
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
        HStack(spacing: 6) {
            typeTabButton("Expense", icon: "arrow.up.right", tint: Palette.coral)
            typeTabButton("Income", icon: "arrow.down.left", tint: Palette.green)
            typeTabButton("Transfer", icon: "arrow.left.arrow.right", tint: Color(red: 0.40, green: 0.72, blue: 0.90))
        }
        .padding(5)
        .background(Palette.card, in: Capsule())
        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
    }

    private func typeTabButton(_ opt: String, icon: String, tint: Color) -> some View {
        Button {
            withAnimation(.biloSelection) {
                kind = opt
                if opt == "Income" && (category == "Food & dining" || category == "Transfer") {
                    category = "Salary"
                } else if opt == "Expense" && (category == "Salary" || category == "Transfer") {
                    category = scopedFinanceCategories.first?.name ?? "Food & dining"
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(opt)
                    .font(.cabin(size: 14, weight: .semibold))
            }
            .foregroundStyle(kind == opt ? .white : Palette.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                ZStack {
                    if kind == opt {
                        Capsule()
                            .fill(tint.opacity(0.24))
                            .overlay(Capsule().stroke(tint.opacity(0.7), lineWidth: 1.2))
                            .matchedGeometryEffect(id: "editTxTypePill", in: pickerNamespace)
                    }
                }
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var accountPickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kind == "Income" ? "Deposit into" : "Paid from")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { accName in
                    Button(accName) { account = accName }
                }
            } label: {
                let tint = account.isEmpty ? Palette.muted : accountTint(for: account)
                HStack(spacing: 10) {
                    Image(systemName: account.isEmpty ? "creditcard.fill" : accountIcon(for: account))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(account.isEmpty ? "Select account" : account)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(account.isEmpty ? Palette.muted : Palette.ink)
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
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("From account")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.map(\.name), id: \.self) { accName in
                        Button(accName) {
                            account = accName
                            if targetAccount == accName {
                                targetAccount = scopedAccounts.first(where: { $0.name != accName })?.name ?? ""
                            }
                        }
                    }
                } label: {
                    let tint = account.isEmpty ? Palette.muted : accountTint(for: account)
                    HStack(spacing: 10) {
                        Image(systemName: account.isEmpty ? "creditcard.fill" : accountIcon(for: account))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(account.isEmpty ? "Select account" : account)
                            .font(.cabin(size: 15, weight: .medium))
                            .foregroundStyle(account.isEmpty ? Palette.muted : Palette.ink)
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
                    ForEach(scopedAccounts.filter { $0.name != account }.map(\.name), id: \.self) { accName in
                        Button(accName) { targetAccount = accName }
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

    private var categoryPickerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Select category")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(categories.indices, id: \.self) { index in
                        categoryButton(categories[index])
                    }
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

    private var dateSection: some View {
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

    private var recurringSection: some View {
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
                                            .matchedGeometryEffect(id: "editTxRecurringPill", in: pickerNamespace)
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

    private func resolveInitialFrequencyIfNeeded() {
        guard !didResolveInitialFrequency else { return }
        didResolveInitialFrequency = true

        guard transaction.type == "Expense",
              let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) else { return }

        let txTitle = transaction.title
        let txCategory = transaction.categoryName
        if let matchedBill = bills.first(where: { b in
            (targetWorkspace?.matches(workspaceId: b.workspaceId) ?? true) &&
            b.title == txTitle &&
            (b.categoryName == txCategory || b.categoryName.isEmpty)
        }) {
            recurringFrequency = matchedBill.frequency
        }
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

    private var splitSection: some View {
        let calc = ExpenseSplitCalculator.calculate(draft: splitDraft, transactionTotal: amountValue)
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

    private func saveChanges() {
        guard amountValue > 0 else { return }

        let oldTitle = transaction.title
        let oldCategory = transaction.categoryName

        // 1. Reverse old balance effect
        FinanceSyncCoordinator.reverseBalanceChange(for: transaction, accounts: scopedAccounts, in: modelContext)

        // 2. Update transaction properties
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeFrequency = (kind == "Expense") ? recurringFrequency : nil
        transaction.amount = amountValue
        transaction.type = kind
        transaction.accountName = account
        transaction.date = date
        transaction.isRecurring = activeFrequency != nil

        if kind == "Transfer" {
            transaction.title = "Transfer: \(account) ➔ \(targetAccount.isEmpty ? "Account" : targetAccount)"
            transaction.categoryName = "Transfer"
        } else {
            transaction.title = trimmedTitle.isEmpty ? category : trimmedTitle
            transaction.categoryName = category
        }

        // 3. Apply new balance effect
        FinanceSyncCoordinator.applyBalanceChange(for: transaction, accounts: scopedAccounts, in: modelContext)

        // 3b. Sync group split
        if kind == "Expense" && splitDraft.isActive {
            ExpenseSplitService.upsertSplit(draft: splitDraft, for: transaction, in: modelContext)
        } else if kind != "Reimbursement" {
            ExpenseSplitService.removeSplit(for: transaction, in: modelContext)
        }

        // Sync recurring bill
        let newTitle = transaction.title
        let newCategory = transaction.categoryName
        if let bills = try? modelContext.fetch(FetchDescriptor<FinanceBill>()) {
            let matchingBills = bills.filter { b in
                (targetWorkspace?.matches(workspaceId: b.workspaceId) ?? true) &&
                ((b.title == oldTitle && (b.categoryName == oldCategory || b.categoryName.isEmpty)) ||
                 (b.title == newTitle && (b.categoryName == newCategory || b.categoryName.isEmpty)))
            }

            if let frequency = activeFrequency {
                if let existingBill = matchingBills.first {
                    existingBill.title = newTitle
                    existingBill.amount = Int(amountValue.rounded())
                    existingBill.frequency = frequency
                    existingBill.categoryName = newCategory
                    existingBill.accountName = account
                    for extra in matchingBills.dropFirst() {
                        modelContext.delete(extra)
                    }
                } else {
                    let bill = FinanceBill(
                        title: newTitle,
                        amount: Int(amountValue.rounded()),
                        dueDate: date,
                        frequency: frequency,
                        categoryName: newCategory,
                        accountName: account,
                        workspaceId: transaction.workspaceId ?? targetWorkspace?.id
                    )
                    modelContext.insert(bill)
                }
            } else {
                for b in matchingBills {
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
        FinanceSyncCoordinator.reverseBalanceChange(for: transaction, accounts: scopedAccounts, in: modelContext)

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

        // 2b. Remove linked split if this was a split expense
        if transaction.isSplitExpense {
            ExpenseSplitService.removeSplit(for: transaction, in: modelContext)
        }

        // 3. Delete model
        modelContext.delete(transaction)

        // 4. Save and sync
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
