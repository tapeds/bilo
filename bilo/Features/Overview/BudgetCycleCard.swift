import SwiftUI
import SwiftData

struct BudgetCycleCard: View {
    @Query private var categories: [FinanceCategory]
    @Query private var preferences: [FinancePreferences]
    @Query private var transactions: [FinanceTransaction]

    private var startDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }
    private var budgetLimit: Int { categories.reduce(0) { $0 + $1.budget } }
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
        transactions.filter {
            $0.type == "Expense" && FinanceMonthCycle.contains($0.date, cycleStarting: cycleStart, startDay: startDay)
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
        categories.filter { category in
            let actual = cycleExpenses.filter { $0.categoryName == category.name }.reduce(0) { $0 + $1.amount }
            return category.budget > 0 && actual > Double(category.budget * elapsedDays / cycleLength)
        }.count
    }
    private var activeBudgetCount: Int { categories.filter { $0.budget > 0 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(FinanceMonthCycle.title(for: cycleStart, startDay: startDay))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                Spacer()
                Text("\(overPaceCount) of \(activeBudgetCount) over pace")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.accent)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(overPace > 0 ? "Running hot" : "On track")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.accent)
                Text(spent, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                    .font(.system(size: 33, weight: .bold, design: .rounded)).tracking(-0.8).foregroundStyle(Palette.ink)
                Text("of \(budgetLimit, format: .currency(code: currencyCode).precision(.fractionLength(0))) total budget")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
            }
            if budgetLimit > 0 {
                if overPace > 0 {
                    Label("\(overPace.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) over pace", systemImage: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Palette.accent.opacity(0.16), in: Capsule())
                }
                BudgetUsageGraph(budgetLimit: budgetLimit, cycleLength: cycleLength, elapsedDays: elapsedDays, dailySpending: dailySpending)
            } else {
                Text("Add budgets to your categories in settings to see your monthly plan.")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    .padding(.vertical, 18)
            }
            HStack(spacing: 0) {
                metric(title: "Remaining", value: remaining, tint: Palette.accent)
                metricDivider
                metric(title: "Daily average", value: dailyAverage, tint: .white)
                metricDivider
                VStack(alignment: .leading, spacing: 5) {
                    Text("Days left").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
                    Text("\(daysRemaining)").font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var metricDivider: some View {
        Rectangle().fill(Palette.line).frame(width: 1, height: 31).padding(.horizontal, 8)
    }

    private func metric(title: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
            Text(value, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                .font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BudgetUsageGraph: View {
    let budgetLimit: Int
    let cycleLength: Int
    let elapsedDays: Int
    let dailySpending: [Int]

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let inset: CGFloat = 3
                let width = max(size.width - inset * 2, 1)
                let height = max(size.height - inset * 2, 1)
                func point(day: Int, amount: Int) -> CGPoint {
                    let x = inset + CGFloat(day) / CGFloat(max(cycleLength, 1)) * width
                    let fraction = min(CGFloat(amount) / CGFloat(max(budgetLimit, 1)), 1.08)
                    return CGPoint(x: x, y: inset + height - fraction * height)
                }
                var target = Path()
                target.move(to: point(day: 0, amount: 0))
                for day in 1...max(cycleLength, 1) {
                    target.addLine(to: point(day: day, amount: budgetLimit * day / max(cycleLength, 1)))
                }
                context.stroke(target, with: .color(.white.opacity(0.38)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4]))

                var actual = Path()
                actual.move(to: point(day: 0, amount: 0))
                var cumulative = 0
                for day in 1...max(elapsedDays, 1) {
                    cumulative += dailySpending.indices.contains(day - 1) ? dailySpending[day - 1] : 0
                    actual.addLine(to: point(day: day, amount: cumulative))
                }
                var fill = actual
                fill.addLine(to: point(day: max(elapsedDays, 1), amount: 0))
                fill.closeSubpath()
                context.fill(fill, with: .color(Palette.accent.opacity(0.12)))
                context.stroke(actual, with: .color(Palette.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                if elapsedDays > 0 {
                    let dot = CGRect(origin: CGPoint(x: point(day: elapsedDays, amount: cumulative).x - 4, y: point(day: elapsedDays, amount: cumulative).y - 4), size: CGSize(width: 8, height: 8))
                    context.fill(Path(ellipseIn: dot), with: .color(Palette.accent))
                }
            }
        }
        .frame(height: 92)
        .accessibilityLabel("Budget spending compared with expected pace")
    }
}

#Preview {
    BudgetCycleCard().padding().background(Palette.paper)
}
