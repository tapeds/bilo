import SwiftUI

struct AccountCard: View {
    let name: String
    let kind: String
    let balance: String
    let symbol: String
    let tint: Color
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text(kind)
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(balance)
                    .font(.cabin(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
        .accessibilityLabel("\(name), \(kind), balance \(balance)")
        .accessibilityHint("Edit account details")
    }
}

struct CreditAccountCard: View {
    let summary: CreditStatementSummary
    let currencyCode: String
    let tint: Color
    let onTap: () -> Void

    private var account: FinanceAccount { summary.account }

    private var statusText: String {
        if summary.totalOwed == 0 {
            return "Paid off"
        }
        let dateStr = summary.nextDueDate.formatted(.dateTime.month(.abbreviated).day())
        if summary.isOverdue {
            return "Overdue · \(dateStr)"
        }
        if summary.dueAmount > 0 {
            return "Due \(dateStr) · \(MoneyFormatter.formatCompactCurrency(summary.dueAmount, code: currencyCode))"
        }
        return "Due \(dateStr)"
    }

    private var statusColor: Color {
        if summary.totalOwed == 0 { return Palette.green }
        if summary.isOverdue { return Palette.coral }
        return Palette.yellow
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: CategoryStyle.accountIcon(forKind: account.kind))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name)
                            .font(.cabin(size: 15, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        Text(statusText)
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(statusColor)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(MoneyFormatter.formatCurrency(summary.totalOwed, code: currencyCode))
                            .font(.cabin(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(summary.totalOwed > 0 ? Palette.ink : Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if let limit = account.creditLimit, limit > 0 {
                            Text("of \(MoneyFormatter.formatCompactCurrency(limit, code: currencyCode))")
                                .font(.cabin(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Palette.muted)
                        }
                    }
                }

                if let limit = account.creditLimit, limit > 0 {
                    let ratio = (Double(summary.totalOwed) / Double(limit)).clamped(to: 0...1)
                    let barColor: Color = ratio >= 0.85 ? Palette.coral : (ratio >= 0.6 ? Palette.yellow : tint)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Palette.line.opacity(0.45))
                            Capsule()
                                .fill(barColor)
                                .frame(width: max(proxy.size.width * ratio, summary.totalOwed > 0 ? 4 : 0))
                        }
                    }
                    .frame(height: 4)
                    .padding(.leading, 34)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
        .accessibilityLabel("\(account.name), Credit, owed \(MoneyFormatter.formatCurrency(summary.totalOwed, code: currencyCode)), \(statusText)")
        .accessibilityHint("View credit statement and pay bill")
    }
}
