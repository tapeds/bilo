import SwiftUI

struct TopCategoryItem: Identifiable {
    let id = UUID()
    let name: String
    let amount: Int
    let icon: String
    let color: Color
    let percentage: Double
}

private func formatCurrency(_ amount: Int, code: String) -> String {
    let locale = code == "IDR" ? Locale(identifier: "id_ID") : .current
    return amount.formatted(.currency(code: code).locale(locale).precision(.fractionLength(0)))
}

private func formatCompact(_ amount: Int, code: String) -> String {
    if code == "IDR" {
        if abs(amount) >= 1_000_000 {
            let formatted = String(format: "%.1f", Double(amount) / 1_000_000.0).replacingOccurrences(of: ".0", with: "")
            return "Rp \(formatted) jt"
        } else if abs(amount) >= 1_000 {
            return "Rp \(amount / 1_000) rb"
        }
        return "Rp \(amount)"
    }
    return amount.formatted(.currency(code: code).precision(.fractionLength(0)))
}

// MARK: - Safe To Spend Compact Tile

struct SafeToSpendBentoCard: View {
    let safePerDay: Int
    let dailyAverage: Int
    let currencyCode: String

    private var hasHeadroom: Bool {
        safePerDay >= dailyAverage
    }

    private var paceDifference: Int {
        abs(safePerDay - dailyAverage)
    }

    private var paceColor: Color {
        if safePerDay == 0 {
            return Palette.coral
        } else if hasHeadroom {
            return Palette.green
        } else {
            return Palette.yellow
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(paceColor)
                Text("Safe to spend")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(formatCurrency(safePerDay, code: currencyCode))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    Text("/ day")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }

                HStack(spacing: 4) {
                    Image(systemName: hasHeadroom ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 10, weight: .bold))
                    Text(hasHeadroom ? "\(formatCompact(paceDifference, code: currencyCode)) headroom" : "\(formatCompact(paceDifference, code: currencyCode)) over avg")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(paceColor)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

// MARK: - Upcoming Bills Compact Tile

struct UpcomingBillsBentoCard: View {
    let totalDue: Int
    let billCount: Int
    let earliestBill: FinanceBill?
    let currencyCode: String

    private func formatDueDate(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInTomorrow(date) {
            return "Tomorrow"
        }
        let now = calendar.startOfDay(for: .now)
        let due = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: now, to: due).day ?? 0
        if days > 1 && days <= 7 {
            return "in \(days)d"
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.accent)
                    Text("Upcoming")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Text("\(billCount) due")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(formatCurrency(totalDue, code: currencyCode))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)

                if let earliestBill {
                    HStack(spacing: 4) {
                        Text("Next: \(earliestBill.title)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                        Text("· \(formatDueDate(earliestBill.dueDate))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                            .lineLimit(1)
                    }
                } else {
                    Text("No bills due soon")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

// MARK: - Cash Flow Compact Tile

struct CashFlowBentoCard: View {
    let netAmount: Int
    let income: Int
    let expenses: Int
    let currencyCode: String

    private var isPositive: Bool { netAmount >= 0 }

    private var savingsRate: Int {
        guard income > 0 else { return 0 }
        return Int(round(Double(netAmount) / Double(income) * 100))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cash flow")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if income > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: isPositive ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 9, weight: .bold))
                        Text("\(savingsRate)% saved")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(isPositive ? Palette.green : Palette.coral)
                }
            }

            Text("\(isPositive ? "+" : "")\(formatCurrency(netAmount, code: currencyCode))")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(isPositive ? Palette.green : Palette.coral)
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            CashFlowRatioBar(income: income, expenses: expenses)
                .padding(.top, 2)

            HStack {
                Text("In \(formatCompact(income, code: currencyCode))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.green)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("Out \(formatCompact(expenses, code: currencyCode))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.coral)
                    .lineLimit(1)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

private struct CashFlowRatioBar: View {
    let income: Int
    let expenses: Int

    private var total: Double {
        Double(max(income + expenses, 1))
    }
    private var inFraction: Double {
        min(max(Double(income) / total, 0.08), 0.92)
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 2) {
                // Inflow segment (green)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Palette.green, Palette.green.opacity(0.75)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * inFraction)

                // Outflow segment (coral)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Palette.coral.opacity(0.75), Palette.coral],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Net Worth Compact Tile

struct NetWorthBentoCard: View {
    let totalAssets: Int
    let accountCount: Int
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Net worth")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Text("\(accountCount) \(accountCount == 1 ? "account" : "accounts")")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }

            Text(formatCurrency(totalAssets, code: currencyCode))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            SparklineWave(tint: Palette.accent)
                .padding(.top, 4)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

private struct SparklineWave: View {
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            Path { path in
                path.move(to: CGPoint(x: 0, y: h * 0.75))
                path.addCurve(
                    to: CGPoint(x: w * 0.45, y: h * 0.45),
                    control1: CGPoint(x: w * 0.18, y: h * 0.85),
                    control2: CGPoint(x: w * 0.32, y: h * 0.30)
                )
                path.addCurve(
                    to: CGPoint(x: w, y: h * 0.20),
                    control1: CGPoint(x: w * 0.65, y: h * 0.60),
                    control2: CGPoint(x: w * 0.82, y: h * 0.15)
                )
            }
            .stroke(
                LinearGradient(
                    colors: [tint.opacity(0.35), tint],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
            )

            // Endpoint glow dot
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
                .shadow(color: tint.opacity(0.8), radius: 4)
                .position(x: max(w - 2, 0), y: h * 0.20)
        }
        .frame(height: 26)
    }
}

// MARK: - Top Categories Wide Card

struct TopCategoriesBentoCard: View {
    let items: [TopCategoryItem]
    let totalExpenses: Int
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Top spending")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(formatCurrency(totalExpenses, code: currencyCode))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.muted)
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "cart")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.muted)
                    Text("No expenses logged yet this cycle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.vertical, 8)
            } else {
                CategoryProportionalBar(items: items)
                    .padding(.bottom, 2)

                VStack(spacing: 8) {
                    ForEach(items.prefix(4)) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.icon)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(item.color)
                                .frame(width: 14)
                            Text(item.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            HStack(spacing: 6) {
                                Text("\(Int(round(item.percentage * 100)))%")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(item.color)
                                Text(formatCompact(item.amount, code: currencyCode))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.muted)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 20)
    }
}

private struct CategoryProportionalBar: View {
    let items: [TopCategoryItem]

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            HStack(spacing: 2) {
                ForEach(items.prefix(4)) { item in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(item.color)
                        .frame(width: max(total * item.percentage - 2, 6))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 6)
    }
}
