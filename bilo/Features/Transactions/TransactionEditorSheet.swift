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
    @State private var showingAmountEntry = false
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @State private var didLoadSplit = false
    @Namespace private var pickerNamespace

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

    init(transaction: FinanceTransaction) {
        self.transaction = transaction
        _title = State(initialValue: transaction.title)
        _amountText = State(initialValue: MoneyFormatter.formatEditableAmount(transaction.amount))
        _kind = State(initialValue: transaction.type)
        _account = State(initialValue: transaction.accountName)
        _category = State(initialValue: transaction.categoryName)
        _date = State(initialValue: transaction.date)
        _recurringFrequency = State(initialValue: transaction.isRecurring ? "Monthly" : nil)

        let target = FinanceSyncCoordinator.targetAccountName(for: transaction) ?? ""
        _targetAccount = State(initialValue: target)
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: transaction.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedFinanceCategories: [FinanceCategory] { savedFinanceCategories.scoped(to: targetWorkspace) }
    private var scopedAccounts: [FinanceAccount] { savedAccounts.scoped(to: targetWorkspace) }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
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
        MoneyFormatter.parseDouble(amountText)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if kind != "Reimbursement" && kind != "CreditPayment" {
                        typePicker
                    }

                    AmountTriggerCard(
                        label: "Amount",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(amountValue.roundedInt, code: currencyCode),
                        action: { showingAmountEntry = true }
                    )

                    if kind != "Transfer" && kind != "Reimbursement" && kind != "CreditPayment" {
                        CategoryPickerStrip(label: "Select category", items: categories, selectedName: $category)
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        labeledField(
                            kind == "Income" ? "From where" : "Title",
                            icon: kind == "Income" ? "arrow.down.left.circle" : "building.2",
                            placeholder: kind == "Income" ? "e.g. Salary, Client, Freelance" : "e.g. Groceries, Coffee",
                            text: $title
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else if kind == "Reimbursement" || kind == "CreditPayment" {
                        labeledField(
                            "Title",
                            icon: kind == "CreditPayment" ? "creditcard.fill" : "person.2.fill",
                            placeholder: kind == "CreditPayment" ? "Credit payment" : "Repayment note",
                            text: $title
                        )
                    }

                    if kind == "Transfer" {
                        transferAccountsSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else {
                        AccountPickerCard(
                            label: kind == "Income" ? "Deposit into" : "Paid from",
                            accounts: scopedAccounts,
                            selectedAccountName: $account
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    DatePickerCard(label: "Date", date: $date, displayedComponents: [.date, .hourAndMinute])

                    if kind == "Expense" {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Split expense")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            SplitSummaryRow(
                                draft: splitDraft,
                                transactionTotal: amountValue,
                                currencyCode: currencyCode,
                                action: { showingSplitSheet = true }
                            )
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Recurring")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            SegmentedPillPicker(
                                options: frequencyOptions,
                                selection: recurringFrequency,
                                namespace: pickerNamespace,
                                pillId: "editTxRecurringPill",
                                label: { $0 },
                                activeTint: { _ in Palette.accent },
                                onSelect: { opt in
                                    recurringFrequency = (recurringFrequency == opt) ? nil : opt
                                }
                            )
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    DestructiveDeleteButton(
                        label: "Delete Transaction",
                        dialogTitle: "Delete this transaction?",
                        dialogMessage: "This will remove the transaction and restore the account balance.",
                        confirmLabel: "Delete Transaction",
                        onDelete: deleteTransaction
                    )
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Edit Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: "Save",
                saveDisabled: amountValue <= 0,
                onCancel: { dismiss() },
                onSave: { saveChanges() }
            )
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
                    set: { amountText = MoneyFormatter.formatEditableAmount($0) }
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
                currencyCode: currencyCode,
                title: "Set amount",
                subtitle: "Transaction amount",
                buttonTitle: "Set amount"
            )
        }
    }

    private var typePicker: some View {
        SegmentedPillPicker(
            options: ["Expense", "Income", "Transfer"],
            selection: kind,
            namespace: pickerNamespace,
            pillId: "editTxTypePill",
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
            onSelect: { opt in
                kind = opt
                if opt == "Income" && (category == "Food & dining" || category == "Transfer") {
                    category = "Salary"
                } else if opt == "Expense" && (category == "Salary" || category == "Transfer") {
                    category = scopedFinanceCategories.first?.name ?? "Food & dining"
                }
            }
        )
    }

    private var transferAccountsSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            AccountPickerCard(
                label: "From account",
                accounts: scopedAccounts,
                selectedAccountName: Binding(
                    get: { account },
                    set: { accName in
                        account = accName
                        if targetAccount == accName {
                            targetAccount = scopedAccounts.first(where: { $0.name != accName })?.name ?? ""
                        }
                    }
                )
            )

            AccountPickerCard(
                label: "To account",
                accounts: scopedAccounts.filter { $0.name != account },
                selectedAccountName: $targetAccount
            )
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

    private func saveChanges() {
        guard amountValue > 0 else { return }

        let oldTitle = transaction.title
        let oldCategory = transaction.categoryName

        // 1. Reverse old balance effect
        FinanceSyncCoordinator.reverseBalanceChange(for: transaction, accounts: scopedAccounts, in: modelContext)

        // 2. Update transaction properties
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedIsCredit = scopedAccounts.first(where: { $0.name == account })?.isCreditAccount ?? false
        let activeFrequency = (kind == "Expense" && !selectedIsCredit) ? recurringFrequency : nil
        transaction.amount = amountValue
        transaction.type = kind
        transaction.accountName = account
        transaction.date = date
        transaction.isRecurring = activeFrequency != nil
        transaction.isCreditCharge = (kind == "Expense" && selectedIsCredit)
        if !transaction.isCreditCharge {
            transaction.installmentMonths = nil
            transaction.installmentMonthlyAmount = nil
            transaction.installmentFee = nil
        }

        if kind == "Transfer" {
            transaction.title = "Transfer: \(account) ➔ \(targetAccount.isEmpty ? "Account" : targetAccount)"
            transaction.categoryName = "Transfer"
        } else if kind == "CreditPayment" {
            transaction.title = trimmedTitle.isEmpty ? "Paid \(transaction.creditPaymentAccountName ?? "Credit")" : trimmedTitle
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
                    existingBill.amount = amountValue.roundedInt
                    existingBill.frequency = frequency
                    existingBill.categoryName = newCategory
                    existingBill.accountName = account
                    for extra in matchingBills.dropFirst() {
                        modelContext.delete(extra)
                    }
                } else {
                    let bill = FinanceBill(
                        title: newTitle,
                        amount: amountValue.roundedInt,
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
