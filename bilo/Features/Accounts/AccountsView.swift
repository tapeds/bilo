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

        VStack(alignment: .leading, spacing: 16) {
            totalAssetsCard(hasCredit: hasCredit)
            if snapshot.accounts.isEmpty {
                EmptyStateCard(icon: "creditcard", message: "No accounts yet")
            } else {
                if !liquidAccounts.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Your accounts")
                            .font(.cabin(size: 18, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.top, 4)

                        VStack(spacing: 11) {
                            ForEach(liquidAccounts) { account in
                                AccountCard(
                                    name: account.name,
                                    kind: "\(account.kind) · \(snapshot.currencyCode)",
                                    balance: MoneyFormatter.formatCurrency(account.balance, code: snapshot.currencyCode),
                                    symbol: CategoryStyle.accountIcon(forKind: account.kind),
                                    tint: CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
                                ) {
                                    onEditAccount(account)
                                }
                                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                            }
                        }
                        .animation(.biloData, value: liquidAccounts.map(\.persistentModelID))
                    }
                }

                if hasCredit {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Credit & PayLater")
                                .font(.cabin(size: 18, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            if snapshot.totalCreditOwed > 0 {
                                Text("\(MoneyFormatter.formatCompactCurrency(snapshot.totalCreditOwed, code: snapshot.currencyCode)) owed")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.yellow)
                            }
                        }
                        .padding(.top, 4)

                        VStack(spacing: 11) {
                            ForEach(creditAccounts) { account in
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
                                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                            }
                        }
                        .animation(.biloData, value: creditAccounts.map(\.persistentModelID))
                    }
                }
            }
        }
    }

    private func totalAssetsCard(hasCredit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(hasCredit ? "Net worth" : "Total assets")
                        .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    Text(
                        snapshot.totalAssets,
                        format: .currency(code: snapshot.currencyCode)
                            .locale(MoneyFormatter.locale(for: snapshot.currencyCode))
                            .precision(.fractionLength(0))
                    )
                    .font(.cabin(size: 33, weight: .bold)).tracking(-0.6).foregroundStyle(Palette.ink)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: snapshot.totalAssets)

                    if hasCredit {
                        HStack(spacing: 6) {
                            Text("Assets \(MoneyFormatter.formatCompactCurrency(snapshot.totalLiquidAssets, code: snapshot.currencyCode))")
                                .foregroundStyle(Palette.muted)
                            Text("·")
                                .foregroundStyle(Palette.muted.opacity(0.6))
                            Text("Credit \(MoneyFormatter.formatCompactCurrency(snapshot.totalCreditOwed, code: snapshot.currencyCode))")
                                .foregroundStyle(snapshot.totalCreditOwed > 0 ? Palette.yellow : Palette.muted)
                        }
                        .font(.cabin(size: 12, weight: .semibold))
                    }
                }
                Spacer(minLength: 4)
            }
        }
        .padding(18)
        .background(Palette.fluidWash(primary: Palette.accent, secondary: Color.white, cornerRadius: 22))
    }
}
