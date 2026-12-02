import SwiftUI
import SwiftData

struct AccountsView: View {
    let snapshot: WorkspaceSnapshot
    let onEditAccount: (FinanceAccount) -> Void
    let onInspectCreditAccount: (FinanceAccount) -> Void

    var body: some View {
        let liquidAccounts = snapshot.liquidAccounts
        let creditAccounts = snapshot.creditAccounts
        let hasCredit = !creditAccounts.isEmpty

        VStack(alignment: .leading, spacing: 18) {
            totalAssetsHero(hasCredit: hasCredit)

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)

            if snapshot.accounts.isEmpty {
                EmptyStateCard(icon: "creditcard", message: "No accounts yet")
            } else {
                if !liquidAccounts.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your accounts")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(liquidAccounts.enumerated()), id: \.element.persistentModelID) { index, account in
                                if index > 0 {
                                    rowDivider
                                }
                                AccountCard(
                                    name: account.name,
                                    kind: "\(account.kind) · \(snapshot.currencyCode)",
                                    balance: MoneyFormatter.formatCurrency(account.balance, code: snapshot.currencyCode),
                                    symbol: CategoryStyle.accountIcon(forKind: account.kind),
                                    tint: CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
                                ) {
                                    onEditAccount(account)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .biloCard(cornerRadius: 14)
                        .animation(.biloData, value: liquidAccounts.map(\.persistentModelID))
                    }
                }

                if hasCredit {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Credit & PayLater")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            Spacer()
                            if snapshot.totalCreditOwed > 0 {
                                Text("\(MoneyFormatter.formatCompactCurrency(snapshot.totalCreditOwed, code: snapshot.currencyCode)) owed")
                                    .font(.cabin(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.yellow)
                            }
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(creditAccounts.enumerated()), id: \.element.persistentModelID) { index, account in
                                if index > 0 {
                                    rowDivider
                                }
                                let summary = CreditAccountCalculator.summarize(
                                    account: account,
                                    transactions: snapshot.transactions
                                )
                                CreditAccountCard(
                                    summary: summary,
                                    currencyCode: snapshot.currencyCode,
                                    tint: CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
                                ) {
                                    onInspectCreditAccount(account)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .biloCard(cornerRadius: 14)
                        .animation(.biloData, value: creditAccounts.map(\.persistentModelID))
                    }
                }
            }
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .padding(.leading, 48)
    }

    private func totalAssetsHero(hasCredit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(hasCredit ? "Net worth" : "Total assets")
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.muted)

            Text(
                snapshot.totalAssets,
                format: .currency(code: snapshot.currencyCode)
                    .locale(MoneyFormatter.locale(for: snapshot.currencyCode))
                    .precision(.fractionLength(0))
            )
            .font(.cabin(size: 40, weight: .bold))
            .monospacedDigit()
            .tracking(-1.0)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .contentTransition(.numericText())
            .animation(.biloData, value: snapshot.totalAssets)

            if hasCredit {
                HStack(spacing: 6) {
                    Text("Assets \(MoneyFormatter.formatCompactCurrency(snapshot.totalLiquidAssets, code: snapshot.currencyCode))")
                        .foregroundStyle(Palette.muted)
                    Text("·")
                        .foregroundStyle(Palette.muted.opacity(0.5))
                    Text("Credit \(MoneyFormatter.formatCompactCurrency(snapshot.totalCreditOwed, code: snapshot.currencyCode))")
                        .foregroundStyle(snapshot.totalCreditOwed > 0 ? Palette.yellow : Palette.muted)
                }
                .font(.cabin(size: 12, weight: .semibold))
                .padding(.top, 2)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
