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
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.24), tint.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(tint.opacity(0.25), lineWidth: 1)
                        )
                        .frame(width: 44, height: 44)

                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(name)
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text(kind)
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                Text(balance)
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .biloCard(cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.biloSpring(scale: 0.98))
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
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.24), tint.opacity(0.12)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(tint.opacity(0.25), lineWidth: 1)
                            )
                            .frame(width: 44, height: 44)

                        Image(systemName: CategoryStyle.accountIcon(forKind: account.kind))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(tint)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(account.name)
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        Text(statusText)
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(statusColor)
                            .lineLimit(1)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(MoneyFormatter.formatCurrency(summary.totalOwed, code: currencyCode))
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(summary.totalOwed > 0 ? Palette.ink : Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if let limit = account.creditLimit, limit > 0 {
                            Text("of \(MoneyFormatter.formatCompactCurrency(limit, code: currencyCode))")
                                .font(.cabin(size: 11, weight: .medium))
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
                    .frame(height: 5)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .biloCard(cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.biloSpring(scale: 0.98))
        .accessibilityLabel("\(account.name), Credit, owed \(MoneyFormatter.formatCurrency(summary.totalOwed, code: currencyCode)), \(statusText)")
        .accessibilityHint("View credit statement and pay bill")
    }
}
