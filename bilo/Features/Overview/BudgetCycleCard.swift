import SwiftUI
import SwiftData

struct BudgetCycleCard: View {
    @Query private var categories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var transactions: [FinanceTransaction]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] {
        categories.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedTransactions: [FinanceTransaction] {
        transactions.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var startDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var budgetLimit: Int { scopedCategories.reduce(0) { $0 + $1.budget } }
    private var cycleStart: Date { FinanceMonthCycle.start(containing: .now, startDay: startDay) }
    private var cycleEnd: Date { FinanceMonthCycle.end(after: cycleStart, startDay: startDay) }
    private var cycleLength: Int {
        max(Calendar.current.dateComponents([.day], from: cycleStart, to: cycleEnd).day.map { $0 + 1 } ?? 30, 1)
    }
    private var elapsedDays: Int {
        let dayCount = Calendar.current.dateComponents([.day], from: cycleStart, to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return min(max(dayCount + 1, 1), cycleLength)
    }
    private var daysRemaining: Int { max(cycleLength - elapsedDays, 0) }
    private var cycleExpenses: [FinanceTransaction] {
        scopedTransactions.filter {
            $0.type == "Expense"
                && $0.title != "Balance adjustment"
                && $0.title != "Initial balance"
                && FinanceMonthCycle.contains($0.date, cycleStarting: cycleStart, startDay: startDay)
        }
    }
    private var dailySpending: [Int] {
        var spending = Array(repeating: 0, count: cycleLength)
        for transaction in cycleExpenses {
            let day = Calendar.current.dateComponents([.day], from: cycleStart, to: transaction.date).day ?? -1
            if spending.indices.contains(day) { spending[day] += Int(transaction.amount.rounded()) }
        }
        return spending
    }
    private var spent: Int { dailySpending.prefix(elapsedDays).reduce(0, +) }
    private var remaining: Int { max(budgetLimit - spent, 0) }
    private var dailyAverage: Int { spent / max(elapsedDays, 1) }
    private var expectedSpend: Int { budgetLimit * elapsedDays / cycleLength }
    private var overPace: Int { max(spent - expectedSpend, 0) }
    private var overPaceCount: Int {
        scopedCategories.filter { category in
            let actual = cycleExpenses.filter { $0.categoryName == category.name }.reduce(0) { $0 + $1.amount }
            return category.budget > 0 && actual > Double(category.budget * elapsedDays / cycleLength)
        }.count
    }
    private var activeBudgetCount: Int { scopedCategories.filter { $0.budget > 0 }.count }

    enum PaceStatus: Equatable {
        case safe      // green: on track or under pace
        case warning   // yellow: not good pace
        case critical  // red: over pace much

        var color: Color {
            switch self {
            case .safe: return Palette.green
            case .warning: return Palette.yellow
            case .critical: return Palette.coral
            }
        }

        var title: String {
            switch self {
            case .safe: return "On track"
            case .warning: return "Pacing fast"
            case .critical: return "Running hot"
            }
        }

        static func status(spent: Int, expectedSpend: Int, budgetLimit: Int) -> PaceStatus {
            guard budgetLimit > 0 else { return .safe }
            if spent <= expectedSpend {
                return .safe
            }
            let overPace = spent - expectedSpend
            let significantThreshold = max(Int(Double(expectedSpend) * 0.20), budgetLimit / 20)
            if spent >= budgetLimit || overPace > significantThreshold {
                return .critical
            }
            return .warning
        }
    }

    private var paceStatus: PaceStatus {
        PaceStatus.status(spent: spent, expectedSpend: expectedSpend, budgetLimit: budgetLimit)
    }

    private var statusTitle: String {
        guard budgetLimit > 0 else { return "No budget set" }
        if spent >= budgetLimit {
            return "Over budget"
        }
        return paceStatus.title
    }

    private var statusColor: Color {
        guard budgetLimit > 0 else { return Palette.muted }
        return paceStatus.color
    }

    private var remainingColor: Color {
        guard budgetLimit > 0 else { return Palette.ink }
        return paceStatus.color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(FinanceMonthCycle.title(for: cycleStart, startDay: startDay))
                    .font(.cabin(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                Spacer()
                Text(activeBudgetCount > 0 ? "\(overPaceCount) of \(activeBudgetCount) over pace" : "No budgets")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(overPaceCount > 0 ? statusColor : Palette.muted)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle)
                    .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(statusColor)
                Text(spent, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                    .font(.cabin(size: 33, weight: .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: spent)
                HStack(spacing: 5) {
                    Text("of \(budgetLimit, format: .currency(code: currencyCode).precision(.fractionLength(0))) total budget")
                        .font(.cabin(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                        .contentTransition(.numericText())
                    if budgetLimit > 0 && overPace > 0 {
                        Text("·")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted.opacity(0.6))
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                            Text("\(overPace.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) ahead")
                                .font(.cabin(size: 12, weight: .semibold))
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(paceStatus.color)
                    }
                }
            }
            if budgetLimit > 0 {
                BudgetUsageGraph(
                    budgetLimit: budgetLimit,
                    cycleLength: cycleLength,
                    elapsedDays: elapsedDays,
                    dailySpending: dailySpending,
                    tint: paceStatus.color
                )
                .padding(.top, 4)
            } else {
                Text("Add budgets to your categories in settings to see your monthly plan.")
                    .font(.cabin(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    .padding(.vertical, 18)
            }
            HStack(spacing: 0) {
                metric(title: "Remaining", formattedText: formatCompactCurrency(remaining), tint: remainingColor)
                metricDivider
                metric(title: "Daily average", formattedText: formatCompactCurrency(dailyAverage), tint: Palette.ink)
                metricDivider
                VStack(alignment: .leading, spacing: 5) {
                    Text("Days left").font(.cabin(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
                    Text(formatCompactNumber(daysRemaining))
                        .font(.cabin(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 22)
    }

    private var currencySymbol: String {
        switch currencyCode {
        case "IDR": return "Rp"
        case "JPY": return "¥"
        case "EUR": return "€"
        case "GBP": return "£"
        default: return "$"
        }
    }

    private func formatCompactNumber(_ value: Int) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "−" : ""
        if absVal >= 1_000_000_000 {
            let formatted = String(format: absVal < 10_000_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)b"
        } else if absVal >= 1_000_000 {
            let formatted = String(format: absVal < 10_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)m"
        } else if absVal >= 1_000 {
            let formatted = String(format: absVal < 100_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)k"
        } else {
            return "\(sign)\(absVal)"
        }
    }

    private func formatCompactCurrency(_ value: Int) -> String {
        let sign = value < 0 ? "−" : ""
        let absFormatted = formatCompactNumber(abs(value))
        return "\(sign)\(currencySymbol) \(absFormatted)"
    }

    private var metricDivider: some View {
        Rectangle().fill(Palette.line).frame(width: 1, height: 31).padding(.horizontal, 8)
    }

    private func metric(title: String, formattedText: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.cabin(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
            Text(formattedText)
                .font(.cabin(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.biloData, value: formattedText)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BudgetUsageGraph: View {
    let budgetLimit: Int
    let cycleLength: Int
    let elapsedDays: Int
    let dailySpending: [Int]
    var tint: Color = Palette.green

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let horizontalInset: CGFloat = 4
                let topInset: CGFloat = 8
                let bottomInset: CGFloat = 4
                let width = max(size.width - horizontalInset * 2, 1)
                let height = max(size.height - topInset - bottomInset, 1)

                func point(day: Int, amount: Int) -> CGPoint {
                    let x = horizontalInset + CGFloat(day) / CGFloat(max(cycleLength, 1)) * width
                    let fraction = min(max(CGFloat(amount) / CGFloat(max(budgetLimit, 1)), 0.0), 1.0)
                    return CGPoint(x: x, y: topInset + height - fraction * height)
                }

                // 1. Horizontal Zero Baseline
                var zeroBaseline = Path()
                zeroBaseline.move(to: point(day: 0, amount: 0))
                zeroBaseline.addLine(to: point(day: cycleLength, amount: 0))
                context.stroke(zeroBaseline, with: .color(Palette.line.opacity(0.40)), style: StrokeStyle(lineWidth: 1))

                // 2. Straight Dotted Budget Pace Baseline
                var target = Path()
                target.move(to: point(day: 0, amount: 0))
                target.addLine(to: point(day: cycleLength, amount: budgetLimit))
                context.stroke(
                    target,
                    with: .color(.white.opacity(0.35)),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [0.001, 6])
                )

                // 3. Actual Spending Curve & Smooth Path
                var points: [CGPoint] = [point(day: 0, amount: 0)]
                var cumulative = 0
                for day in 1...max(elapsedDays, 1) {
                    cumulative += dailySpending.indices.contains(day - 1) ? dailySpending[day - 1] : 0
                    points.append(point(day: day, amount: cumulative))
                }

                var actual = Path()
                actual.move(to: points[0])
                if points.count == 2 {
                    actual.addLine(to: points[1])
                } else {
                    for i in 1..<points.count {
                        let prev = points[i - 1]
                        let curr = points[i]
                        let midX = (prev.x + curr.x) / 2
                        actual.addCurve(
                            to: curr,
                            control1: CGPoint(x: midX, y: prev.y),
                            control2: CGPoint(x: midX, y: curr.y)
                        )
                    }
                }

                let currentCenter = points.last ?? point(day: max(elapsedDays, 1), amount: cumulative)

                // Fill under the curve that fades if far from current
                var fill = actual
                fill.addLine(to: point(day: max(elapsedDays, 1), amount: 0))
                fill.addLine(to: point(day: 0, amount: 0))
                fill.closeSubpath()

                // Subtle base fill under the curve
                let baseGradient = Gradient(stops: [
                    .init(color: tint.opacity(0.08), location: 0.0),
                    .init(color: tint.opacity(0.02), location: 1.0)
                ])
                context.fill(
                    fill,
                    with: .linearGradient(
                        baseGradient,
                        startPoint: CGPoint(x: 0, y: topInset),
                        endPoint: CGPoint(x: 0, y: topInset + height)
                    )
                )

                // Current day glow that fades if far from current
                let glowRadius = max(currentCenter.x - horizontalInset, height * 1.25)
                let fillFadeGradient = Gradient(stops: [
                    .init(color: tint.opacity(0.46), location: 0.0),
                    .init(color: tint.opacity(0.28), location: 0.35),
                    .init(color: tint.opacity(0.10), location: 0.70),
                    .init(color: tint.opacity(0.0), location: 1.0)
                ])
                context.fill(
                    fill,
                    with: .radialGradient(
                        fillFadeGradient,
                        center: currentCenter,
                        startRadius: 0,
                        endRadius: max(glowRadius, 60)
                    )
                )

                context.stroke(actual, with: .color(tint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                // 4. Current Day Dot & Halo
                if elapsedDays > 0 {
                    let dotCenter = currentCenter
                    let haloRect = CGRect(x: dotCenter.x - 7, y: dotCenter.y - 7, width: 14, height: 14)
                    context.fill(Path(ellipseIn: haloRect), with: .color(tint.opacity(0.22)))
                    let dotRect = CGRect(x: dotCenter.x - 4, y: dotCenter.y - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: dotRect), with: .color(tint))
                }
            }
        }
        .frame(height: 128)
        .accessibilityLabel("Budget spending compared with expected pace")
    }
}

#Preview {
    BudgetCycleCard().padding().background(Palette.paper)
}
