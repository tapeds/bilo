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

    @State private var form: TransactionFormModel
    @State private var didResolveInitialFrequency = false
    @State private var showingAmountEntry = false
    @State private var showingInstallmentFeeEntry = false
    @State private var showingInstallmentMonthlyEntry = false
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @State private var didLoadSplit = false
    @Namespace private var pickerNamespace

    init(transaction: FinanceTransaction) {
        self.transaction = transaction
        _form = State(initialValue: TransactionFormModel(transaction: transaction))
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

    private var selectedAccountModel: FinanceAccount? {
        scopedAccounts.first(where: { $0.name == form.accountName })
    }

    private var isSelectedAccountCredit: Bool {
        form.type == .expense && (selectedAccountModel?.isCreditAccount ?? false)
    }

    private var categories: [(name: String, icon: String, color: Color)] {
        if form.type == .income {
            return CategoryStyle.fallbackIncomeCategories
        }
        if scopedFinanceCategories.isEmpty { return CategoryStyle.fallbackExpenseCategories }
        return scopedFinanceCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if form.type.isEditableType {
                        typePicker
                    }

                    AmountTriggerCard(
                        label: "Amount",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(form.principalAmountValue.roundedInt, code: currencyCode),
                        action: { showingAmountEntry = true }
                    )

                    if form.type == .expense || form.type == .income {
                        CategoryPickerStrip(label: "Select category", items: categories, selectedName: $form.categoryName)
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        labeledField(
                            form.type == .income ? "From where" : "Title",
                            icon: form.type == .income ? "arrow.down.left.circle" : "building.2",
                            placeholder: form.type == .income ? "e.g. Salary, Client, Freelance" : "e.g. Groceries, Coffee",
                            text: $form.title
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else if form.type == .reimbursement || form.type == .creditPayment {
                        labeledField(
                            "Title",
                            icon: form.type.icon,
                            placeholder: form.type == .creditPayment ? "Credit payment" : "Repayment note",
                            text: $form.title
                        )
                    }

                    if form.type == .transfer {
                        transferAccountsSection
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else {
                        AccountPickerCard(
                            label: form.type == .income ? "Deposit into" : "Paid from",
                            accounts: scopedAccounts,
                            selectedAccountName: $form.accountName
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }

                    DatePickerCard(label: "Date", date: $form.date, displayedComponents: [.date, .hourAndMinute])

                    if form.type == .expense {
                        if isSelectedAccountCredit {
                            InstallmentPlanSection(
                                form: $form,
                                isCreditAccount: isSelectedAccountCredit,
                                currencyCode: currencyCode,
                                currencySymbol: currencySymbol,
                                namespace: pickerNamespace,
                                pillId: "editTxInstallmentPill",
                                onTapMonthly: { showingInstallmentMonthlyEntry = true },
                                onTapFee: { showingInstallmentFeeEntry = true }
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Split expense")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            SplitSummaryRow(
                                draft: splitDraft,
                                transactionTotal: form.principalAmountValue,
                                currencyCode: currencyCode,
                                action: { showingSplitSheet = true }
                            )
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))

                        if !isSelectedAccountCredit {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Recurring")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                SegmentedPillPicker(
                                    options: RecurringFrequency.allCases,
                                    selection: form.recurringFrequency,
                                    namespace: pickerNamespace,
                                    pillId: "editTxRecurringPill",
                                    label: { $0.rawValue },
                                    activeTint: { _ in Palette.accent },
                                    onSelect: { form.toggleRecurringFrequency($0) }
                                )
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        }
                    }

                    DestructiveDeleteButton(
                        label: "Delete Transaction",
                        dialogTitle: "Delete this transaction?",
                        dialogMessage: "This will remove the transaction and restore the account balance.",
                        confirmLabel: "Delete Transaction",
                        onDelete: deleteTransaction
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle("Edit Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: "Save",
                saveDisabled: !form.isAmountValid,
                onCancel: { dismiss() },
                onSave: { saveChanges() }
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .onAppear {
            let ledger = FinanceLedger(modelContext: modelContext)
            if !didResolveInitialFrequency {
                didResolveInitialFrequency = true
                if let matched = ledger.linkedBillFrequency(for: transaction, workspace: targetWorkspace) {
                    form.recurringFrequency = matched
                }
            }
            if !didLoadSplit {
                didLoadSplit = true
                if let existing = ledger.fetchSplit(id: transaction.splitId) {
                    splitDraft = ExpenseSplitDraft(from: existing)
                }
            }
        }
        .sheet(isPresented: $showingSplitSheet) {
            SplitEditorSheet(
                draft: $splitDraft,
                transactionTotal: Binding(
                    get: { form.principalAmountValue },
                    set: { form.amountText = MoneyFormatter.formatEditableAmount($0) }
                ),
                transactionTitle: form.resolvedTitleForSave,
                transactionDate: form.date,
                currencyCode: currencyCode,
                workspaceId: transaction.workspaceId ?? targetWorkspace?.id
            )
        }
        .sheet(isPresented: $showingAmountEntry) {
            BalanceEntrySheet(
                balanceText: $form.amountText,
                currencySymbol: currencySymbol,
                currencyCode: currencyCode,
                title: "Set amount",
                subtitle: "Transaction amount",
                buttonTitle: "Set amount"
            )
        }
        .sheet(isPresented: $showingInstallmentFeeEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: { form.installmentFeeText },
                    set: { form.updateInstallmentFee($0) }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
            )
        }
        .sheet(isPresented: $showingInstallmentMonthlyEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: {
                        form.installmentMonthlyOverrideText.isEmpty
                            ? String(form.resolvedInstallmentTotals(isCreditAccount: isSelectedAccountCredit).monthly.roundedInt)
                            : form.installmentMonthlyOverrideText
                    },
                    set: { form.updateInstallmentMonthlyOverride($0) }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
            )
        }
    }

    private var typePicker: some View {
        SegmentedPillPicker(
            options: TransactionType.editableTypes,
            selection: form.type,
            namespace: pickerNamespace,
            pillId: "editTxTypePill",
            label: { $0.rawValue },
            icon: { $0.icon },
            activeTint: { opt in
                switch opt {
                case .income: return Palette.green
                case .transfer: return Color(red: 0.40, green: 0.72, blue: 0.90)
                default: return Palette.coral
                }
            },
            onSelect: { opt in
                form.selectType(opt, fallbackExpenseCategory: scopedFinanceCategories.first?.name)
            }
        )
    }

    private var transferAccountsSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            AccountPickerCard(
                label: "From account",
                accounts: scopedAccounts,
                selectedAccountName: Binding(
                    get: { form.accountName },
                    set: { form.selectAccount($0, availableNames: scopedAccounts.map(\.name)) }
                )
            )

            AccountPickerCard(
                label: "To account",
                accounts: scopedAccounts.filter { $0.name != form.accountName },
                selectedAccountName: $form.targetAccountName
            )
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
        guard let draft = form.makeTransactionDraft(
            isCreditAccount: isSelectedAccountCredit,
            workspaceId: transaction.workspaceId ?? targetWorkspace?.id
        ) else { return }

        FinanceLedger(modelContext: modelContext).updateTransaction(
            transaction,
            with: draft,
            splitDraft: splitDraft,
            recurringFrequency: form.recurringFrequency?.rawValue
        )
        dismiss()
    }

    private func deleteTransaction() {
        FinanceLedger(modelContext: modelContext).deleteTransaction(transaction)
        dismiss()
    }
}
