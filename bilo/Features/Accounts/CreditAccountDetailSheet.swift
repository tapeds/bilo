import SwiftUI
import SwiftData

struct CreditAccountDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var savedTransactions: [FinanceTransaction]
    @Query private var savedCategories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let account: FinanceAccount

    @State private var showingPaySheet = false
    @State private var showingEditSheet = false
    @State private var editingTransaction: FinanceTransaction?

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: account.workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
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

    private var summary: CreditStatementSummary {
        CreditAccountCalculator.summarize(account: account, transactions: scopedTransactions)
    }

    private var accountTint: Color {
        CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
    }

    var body: some View {
        let currentSummary = summary

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    heroSummaryCard(currentSummary)

                    if currentSummary.totalOwed > 0 {
                        Button {
                            showingPaySheet = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(currentSummary.dueAmount > 0
                                     ? "Pay \(MoneyFormatter.formatCurrency(currentSummary.dueAmount, code: currencyCode))"
                                     : "Pay balance")
                                    .font(.cabin(size: 16, weight: .semibold))
                            }
                            .foregroundStyle(Palette.paper)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Palette.accent, in: Capsule())
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }

                    if !currentSummary.activeInstallments.isEmpty {
                        installmentsSection(currentSummary.activeInstallments)
                    }

                    activitySection(currentSummary)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
            .navigationTitle(account.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Edit") { showingEditSheet = true }
                        .foregroundStyle(Palette.accent)
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(isPresented: $showingPaySheet) {
            PayCreditSheet(creditAccount: account, summary: currentSummary)
        }
        .sheet(isPresented: $showingEditSheet) {
            AccountEditorSheet(account: account, workspaceId: targetWorkspace?.id)
        }
        .sheet(item: $editingTransaction) { tx in
            TransactionEditorSheet(transaction: tx)
        }
    }

    private func heroSummaryCard(_ summary: CreditStatementSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Total owed")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                    Text(MoneyFormatter.formatCurrency(summary.totalOwed, code: currencyCode))
                        .font(.cabin(size: 30, weight: .bold))
                        .foregroundStyle(summary.totalOwed > 0 ? Palette.ink : Palette.green)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    if summary.totalOwed == 0 {
                        Text("Paid off")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.green)
                    } else if summary.isOverdue {
                        Text("Overdue")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                        Text(summary.nextDueDate.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.coral)
                    } else {
                        Text("Due \(summary.nextDueDate.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.yellow)
                        Text("Cutoff day \(account.effectiveStatementDay)")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }
            }

            if let limit = account.creditLimit, limit > 0 {
                let ratio = (Double(summary.totalOwed) / Double(limit)).clamped(to: 0...1)
                let barColor: Color = ratio >= 0.85 ? Palette.coral : (ratio >= 0.6 ? Palette.yellow : accountTint)

                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Palette.line.opacity(0.45))
                            Capsule()
                                .fill(barColor)
                                .frame(width: max(proxy.size.width * ratio, summary.totalOwed > 0 ? 4 : 0))
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        Text("\(MoneyFormatter.formatCompactCurrency(summary.totalOwed, code: currencyCode)) / \(MoneyFormatter.formatCompactCurrency(limit, code: currencyCode))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        Text("\(MoneyFormatter.formatCompactCurrency(account.availableCredit ?? 0, code: currencyCode)) left")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                    }
                }
            }

            Rectangle().fill(Palette.hairline).frame(height: 1)

            HStack(spacing: 0) {
                metricColumn(
                    title: "Statement due",
                    value: MoneyFormatter.formatCompactCurrency(summary.billedUnpaidAmount, code: currencyCode),
                    color: summary.isOverdue ? Palette.coral : (summary.billedUnpaidAmount > 0 ? Palette.yellow : Palette.muted)
                )
                Rectangle().fill(Palette.hairline).frame(width: 1, height: 28).padding(.horizontal, 10)
                metricColumn(
                    title: "Unbilled",
                    value: MoneyFormatter.formatCompactCurrency(summary.unbilledAmount, code: currencyCode),
                    color: summary.unbilledAmount > 0 ? Palette.ink : Palette.muted
                )
                if summary.futureInstallmentsAmount > 0 {
                    Rectangle().fill(Palette.hairline).frame(width: 1, height: 28).padding(.horizontal, 10)
                    metricColumn(
                        title: "Installments",
                        value: MoneyFormatter.formatCompactCurrency(summary.futureInstallmentsAmount, code: currencyCode),
                        color: Palette.ink
                    )
                }
            }
        }
        .padding(16)
        .biloCard(cornerRadius: 14)
    }

    private func metricColumn(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.cabin(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.cabin(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func installmentsSection(_ items: [ActiveInstallmentStatus]) -> some View {
        let catsByName = Dictionary(scopedCategories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        return VStack(alignment: .leading, spacing: 10) {
            Text("Active installments")
                .font(.cabin(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink)

            VStack(spacing: 8) {
                ForEach(items) { item in
                    let cat = catsByName[item.transaction.categoryName]
                    let icon = cat?.icon ?? CategoryStyle.fallbackIcon(forCategoryName: item.transaction.categoryName)
                    let tint = CategoryStyle.color(named: cat?.colorName, categoryName: item.transaction.categoryName)

                    Button {
                        editingTransaction = item.transaction
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(tint)
                                .frame(width: 36, height: 36)
                                .background(tint.opacity(0.16), in: Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.transaction.title)
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text("\(item.billedMonths)/\(item.totalMonths) billed")
                                        .foregroundStyle(Palette.yellow)
                                    Text("·")
                                        .foregroundStyle(Palette.muted)
                                    Text("\(MoneyFormatter.formatCompactCurrency(item.remainingAmount, code: currencyCode)) left")
                                        .foregroundStyle(Palette.muted)
                                }
                                .font(.cabin(size: 12, weight: .medium))
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(MoneyFormatter.formatCurrency(item.monthlyAmount, code: currencyCode))/mo")
                                    .font(.cabin(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                Text(MoneyFormatter.formatCompactCurrency(item.transaction.amount.roundedInt, code: currencyCode))
                                    .font(.cabin(size: 11, weight: .medium))
                                    .foregroundStyle(Palette.muted)
                            }
                        }
                        .padding(12)
                        .biloCard(cornerRadius: 14)
                    }
                    .buttonStyle(.biloSpring(scale: 0.98))
                }
            }
        }
    }

    private func activitySection(_ summary: CreditStatementSummary) -> some View {
        let combined: [FinanceTransaction] = (summary.charges + summary.payments)
            .sorted { $0.date > $1.date }
        let catsByName = Dictionary(scopedCategories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        return VStack(alignment: .leading, spacing: 10) {
            Text("History")
                .font(.cabin(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink)

            if combined.isEmpty {
                EmptyStateCard(icon: "creditcard", message: "No charges or payments yet")
            } else {
                VStack(spacing: 8) {
                    ForEach(combined) { tx in
                        let isPayment = tx.isCreditPayment || tx.type == "Transfer"
                        let cat = catsByName[tx.categoryName]
                        let icon = isPayment ? "checkmark.circle.fill" : (cat?.icon ?? CategoryStyle.fallbackIcon(forCategoryName: tx.categoryName))
                        let tint = isPayment ? Palette.green : CategoryStyle.color(named: cat?.colorName, categoryName: tx.categoryName)

                        Button {
                            editingTransaction = tx
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: icon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(tint)
                                    .frame(width: 36, height: 36)
                                    .background(tint.opacity(0.16), in: Circle())

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tx.title)
                                        .font(.cabin(size: 15, weight: .semibold))
                                        .foregroundStyle(Palette.ink)
                                        .lineLimit(1)
                                    HStack(spacing: 4) {
                                        Text(tx.date.formatted(.dateTime.month(.abbreviated).day()))
                                            .foregroundStyle(Palette.muted)
                                        if isPayment {
                                            Text("· Paid from \(tx.accountName)")
                                                .foregroundStyle(Palette.green)
                                        } else {
                                            Text("· \(tx.categoryName)")
                                                .foregroundStyle(Palette.muted)
                                            if tx.isInstallment {
                                                Text("· \(tx.effectiveInstallmentMonths)x")
                                                    .foregroundStyle(Palette.yellow)
                                            }
                                        }
                                    }
                                    .font(.cabin(size: 12, weight: .medium))
                                    .lineLimit(1)
                                }

                                Spacer()

                                Text(isPayment
                                     ? "+\(MoneyFormatter.formatCurrency(tx.amount.roundedInt, code: currencyCode))"
                                     : MoneyFormatter.formatCurrency(tx.amount.roundedInt, code: currencyCode))
                                    .font(.cabin(size: 14, weight: .semibold))
                                    .foregroundStyle(isPayment ? Palette.green : Palette.ink)
                                    .lineLimit(1)
                            }
                            .padding(12)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }
                }
            }
        }
    }
}
