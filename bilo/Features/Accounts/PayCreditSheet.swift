import SwiftUI
import SwiftData

struct PayCreditSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var savedAccounts: [FinanceAccount]
    @Query private var savedTransactions: [FinanceTransaction]
    @Query private var savedCategories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let creditAccount: FinanceAccount
    let summary: CreditStatementSummary

    @State private var amountText: String
    @State private var sourceAccountName: String = ""
    @State private var date: Date = .now
    @State private var showingAmountEntry = false

    init(creditAccount: FinanceAccount, summary: CreditStatementSummary) {
        self.creditAccount = creditAccount
        self.summary = summary
        let defaultPayAmount = summary.dueAmount > 0 ? summary.dueAmount : summary.totalOwed
        _amountText = State(initialValue: String(defaultPayAmount))
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: creditAccount.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var liquidAccounts: [FinanceAccount] {
        savedAccounts.scoped(to: targetWorkspace).filter { !$0.isCreditAccount }
    }

    private var scopedTransactions: [FinanceTransaction] {
        savedTransactions.scoped(to: targetWorkspace)
    }

    private var scopedCategories: [FinanceCategory] {
        savedCategories.scoped(to: targetWorkspace)
    }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }

    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var paymentAmount: Int {
        MoneyFormatter.parseInt(amountText)
    }

    private var categoryBreakdown: [(name: String, amount: Int, icon: String, color: Color)] {
        guard paymentAmount > 0 else { return [] }
        let raw = CreditAccountCalculator.categoryBreakdownForPayment(
            paymentAmount: Double(paymentAmount),
            account: creditAccount,
            transactions: scopedTransactions,
            referenceDate: date
        )
        let catsByName = Dictionary(scopedCategories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        return raw
            .map { name, amount in
                let cat = catsByName[name]
                let icon = cat?.icon ?? (name == "Credit" ? "creditcard.fill" : CategoryStyle.fallbackIcon(forCategoryName: name))
                let color = CategoryStyle.color(named: cat?.colorName, categoryName: name)
                return (name: name, amount: amount.roundedInt, icon: icon, color: color)
            }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }

    private var canPay: Bool {
        paymentAmount > 0 && !sourceAccountName.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        AmountTriggerCard(
                            label: "Payment amount",
                            currencySymbol: currencySymbol,
                            formattedValue: MoneyFormatter.formatPlainNumber(paymentAmount, code: currencyCode),
                            action: { showingAmountEntry = true }
                        )

                        if summary.dueAmount > 0 && summary.totalOwed > summary.dueAmount {
                            HStack(spacing: 14) {
                                Button {
                                    amountText = String(summary.dueAmount)
                                } label: {
                                    Text("Statement due (\(MoneyFormatter.formatCompactCurrency(summary.dueAmount, code: currencyCode)))")
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .foregroundStyle(paymentAmount == summary.dueAmount ? Palette.accent : Palette.muted)
                                }
                                .buttonStyle(.plain)

                                Text("·")
                                    .font(.cabin(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.muted.opacity(0.6))

                                Button {
                                    amountText = String(summary.totalOwed)
                                } label: {
                                    Text("Full balance (\(MoneyFormatter.formatCompactCurrency(summary.totalOwed, code: currencyCode)))")
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .foregroundStyle(paymentAmount == summary.totalOwed ? Palette.accent : Palette.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 4)
                        }
                    }

                    if liquidAccounts.isEmpty {
                        EmptyStateCard(icon: "building.columns", message: "Add a Bank, E-wallet, or Cash account first")
                    } else {
                        AccountPickerCard(
                            label: "Pay from",
                            accounts: liquidAccounts,
                            selectedAccountName: $sourceAccountName
                        )
                    }

                    DatePickerCard(label: "Payment date", date: $date, displayedComponents: [.date, .hourAndMinute])

                    if !categoryBreakdown.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Budget attribution")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)

                            VStack(spacing: 0) {
                                ForEach(Array(categoryBreakdown.enumerated()), id: \.element.name) { idx, item in
                                    HStack(spacing: 10) {
                                        Image(systemName: item.icon)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(item.color)
                                            .frame(width: 24)
                                        Text(item.name)
                                            .font(.cabin(size: 14, weight: .medium))
                                            .foregroundStyle(Palette.ink)
                                        Spacer()
                                        Text(MoneyFormatter.formatCurrency(item.amount, code: currencyCode))
                                            .font(.cabin(size: 14, weight: .semibold))
                                            .foregroundStyle(Palette.ink)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)

                                    if idx < categoryBreakdown.count - 1 {
                                        Divider().overlay(Palette.line)
                                    }
                                }
                            }
                            .biloCard(cornerRadius: 14)
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Pay \(creditAccount.name)")
            .navigationBarTitleDisplayMode(.inline)
            .biloEditorToolbar(
                saveTitle: "Pay",
                saveDisabled: !canPay,
                onCancel: { dismiss() },
                onSave: { commitPayment() }
            )
        }
        .foregroundStyle(Palette.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .onAppear {
            if sourceAccountName.isEmpty, let first = liquidAccounts.first {
                sourceAccountName = first.name
            }
        }
        .sheet(isPresented: $showingAmountEntry) {
            BalanceEntrySheet(balanceText: $amountText, currencySymbol: currencySymbol, currencyCode: currencyCode)
        }
    }

    private func commitPayment() {
        guard canPay else { return }
        let rawBreakdown = CreditAccountCalculator.categoryBreakdownForPayment(
            paymentAmount: Double(paymentAmount),
            account: creditAccount,
            transactions: scopedTransactions,
            referenceDate: date
        )
        let primaryCategory = rawBreakdown.max(by: { $0.value < $1.value })?.key ?? "Credit"
        let breakdownJSON = FinanceTransaction.encodeCreditCategoryBreakdown(rawBreakdown)

        let paymentTx = FinanceTransaction(
            title: "Paid \(creditAccount.name)",
            amount: Double(paymentAmount),
            type: "CreditPayment",
            accountName: sourceAccountName,
            categoryName: primaryCategory,
            date: date,
            isRecurring: false,
            workspaceId: targetWorkspace?.id,
            creditPaymentAccountName: creditAccount.name,
            creditCategoryBreakdownJSON: breakdownJSON
        )

        modelContext.insert(paymentTx)
        FinanceSyncCoordinator.applyBalanceChange(
            for: paymentTx,
            accounts: savedAccounts.scoped(to: targetWorkspace),
            in: modelContext
        )
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
