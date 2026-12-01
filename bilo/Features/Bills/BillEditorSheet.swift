import SwiftUI
import SwiftData

struct BillEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [FinancePreferences]
    @Query private var categories: [FinanceCategory]
    @Query private var accounts: [FinanceAccount]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let bill: FinanceBill

    @State private var title: String
    @State private var amountText: String
    @State private var dueDate: Date
    @State private var frequency: String
    @State private var selectedCategory: String
    @State private var selectedAccount: String
    @State private var showingAmountEntry = false
    @Namespace private var pickerNamespace

    init(bill: FinanceBill) {
        self.bill = bill
        _title = State(initialValue: bill.title)
        _amountText = State(initialValue: String(bill.amount))
        _dueDate = State(initialValue: bill.dueDate)
        _frequency = State(initialValue: bill.frequency)
        _selectedCategory = State(initialValue: bill.categoryName)
        _selectedAccount = State(initialValue: bill.accountName)
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: bill.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] { categories.scoped(to: targetWorkspace) }
    private var scopedAccounts: [FinanceAccount] { accounts.scoped(to: targetWorkspace) }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var amountValue: Int {
        MoneyFormatter.parseInt(amountText)
    }

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

    private var categoryItems: [(name: String, icon: String, color: Color)] {
        if scopedCategories.isEmpty { return CategoryStyle.fallbackExpenseCategories }
        return scopedCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    AmountTriggerCard(
                        label: "Amount",
                        currencySymbol: currencySymbol,
                        formattedValue: MoneyFormatter.formatPlainNumber(amountValue, code: currencyCode),
                        action: { showingAmountEntry = true }
                    )

                    CategoryPickerStrip(
                        label: "Select category",
                        items: categoryItems,
                        selectedName: $selectedCategory
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bill Title")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            Image(systemName: "building.2")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.muted)
                            TextField("e.g. Internet, Gym membership", text: $title)
                                .font(.cabin(size: 15, weight: .medium))
                                .tint(Palette.accent)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .biloCard(cornerRadius: 14)
                    }

                    if !scopedAccounts.isEmpty {
                        AccountPickerCard(
                            label: "Paid from",
                            accounts: scopedAccounts,
                            selectedAccountName: $selectedAccount
                        )
                    }

                    DatePickerCard(label: "Next Due Date", date: $dueDate)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Frequency")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        SegmentedPillPicker(
                            options: frequencyOptions,
                            selection: frequency,
                            namespace: pickerNamespace,
                            pillId: "editBillFrequencyPill",
                            label: { $0 },
                            activeTint: { _ in Palette.accent },
                            onSelect: { frequency = $0 }
                        )
                    }

                    Spacer(minLength: 10)

                    DestructiveDeleteButton(
                        label: "Delete Bill",
                        dialogTitle: "Delete '\(bill.title)'?",
                        dialogMessage: "This will remove the scheduled bill. Past transactions will remain intact.",
                        confirmLabel: "Delete Bill",
                        onDelete: deleteBill
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle("Edit Bill")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: "Save",
                saveDisabled: trimmedTitle.isEmpty,
                onCancel: { dismiss() },
                onSave: { saveChanges() }
            )
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(isPresented: $showingAmountEntry) {
            BalanceEntrySheet(
                balanceText: $amountText,
                currencySymbol: currencySymbol,
                currencyCode: currencyCode,
                title: "Set amount",
                subtitle: "Bill amount",
                buttonTitle: "Set amount"
            )
        }
    }

    private func saveChanges() {
        guard !trimmedTitle.isEmpty else { return }
        FinanceLedger(modelContext: modelContext).updateBill(
            bill,
            title: trimmedTitle,
            amount: amountValue,
            dueDate: dueDate,
            frequency: frequency,
            categoryName: selectedCategory,
            accountName: selectedAccount.isEmpty ? (scopedAccounts.first?.name ?? "") : selectedAccount
        )
        dismiss()
    }

    private func deleteBill() {
        FinanceLedger(modelContext: modelContext).deleteBill(bill)
        dismiss()
    }
}
