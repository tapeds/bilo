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
    TodayWidgetFormatter.formatCurrency(amount, code: code)
}

private func formatCompact(_ amount: Int, code: String) -> String {
    TodayWidgetFormatter.formatCompactCurrency(amount, code: code)
}

// MARK: - Safe To Spend Compact Tile

struct CategorySafeToSpendItem: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    let safePerDay: Int
    let remainingBudget: Int
    let totalBudget: Int
    var spentToday: Int = 0
}

struct SafeToSpendBentoCard: View {
    let safePerDay: Int
    let dailyAverage: Int
    let currencyCode: String
    var totalBudget: Int = 0
    var spentToday: Int = 0
    var daysRemaining: Int = 1
    var categories: [CategorySafeToSpendItem] = []

    @State private var selectedIndex: Int = 0
    @State private var showingBreakdownSheet: Bool = false

    private var totalPages: Int {
        1 + categories.count
    }

    private var clampedIndex: Int {
        min(max(selectedIndex, 0), max(totalPages - 1, 0))
    }

    private var isCategorySelected: Bool {
        clampedIndex > 0 && (clampedIndex - 1) < categories.count
    }

    private var currentCategory: CategorySafeToSpendItem? {
        isCategorySelected ? categories[clampedIndex - 1] : nil
    }

    private var isOverDailyToday: Bool {
        safePerDay > 0 && spentToday > safePerDay
    }

    private var hasHeadroom: Bool {
        safePerDay >= dailyAverage
    }

    private var paceDifference: Int {
        abs(safePerDay - dailyAverage)
    }

    private var isOutOfBudget: Bool {
        totalBudget > 0 && safePerDay == 0
    }

    private var paceColor: Color {
        if totalBudget == 0 || paceDifference == 0 {
            return Palette.muted
        } else if isOutOfBudget || isOverDailyToday {
            return Palette.coral
        } else if hasHeadroom {
            return Palette.green
        } else {
            return Palette.yellow
        }
    }

    private var statusIcon: String {
        if totalBudget == 0 || paceDifference == 0 {
            return "minus"
        } else if isOutOfBudget || isOverDailyToday {
            return "exclamationmark.circle"
        } else if hasHeadroom {
            return "arrow.up.right"
        } else {
            return "arrow.down.right"
        }
    }

    private var statusText: String {
        if totalBudget == 0 {
            return "No budget set"
        } else if isOutOfBudget {
            return "Budget exhausted"
        } else if isOverDailyToday {
            return "\(formatCompact(spentToday - safePerDay, code: currencyCode)) over today"
        } else if paceDifference == 0 {
            return "On pace"
        } else if hasHeadroom {
            return "\(formatCompact(paceDifference, code: currencyCode)) headroom"
        } else {
            return "\(formatCompact(paceDifference, code: currencyCode)) over avg"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                if let cat = currentCategory {
                    Image(systemName: cat.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(cat.color)
                    Text(cat.name)
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                } else {
                    Text("Safe to spend")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                if totalPages > 1 {
                    HStack(spacing: 3) {
                        ForEach(0..<totalPages, id: \.self) { idx in
                            Circle()
                                .fill(idx == clampedIndex ? Palette.ink : Palette.muted.opacity(0.35))
                                .frame(width: idx == clampedIndex ? 5 : 4, height: idx == clampedIndex ? 5 : 4)
                        }
                    }
                    .animation(.biloSelection, value: clampedIndex)
                } else {
                    Button {
                        showingBreakdownSheet = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 8, weight: .bold))
                            Text("Track")
                                .font(.cabin(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Palette.accent.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                if let cat = currentCategory {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(cat.safePerDay, code: currencyCode))
                            .font(.cabin(size: 20, weight: .bold))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                            .contentTransition(.numericText())
                            .animation(.biloData, value: cat.safePerDay)
                        Text("/ day")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    let isOverToday = cat.safePerDay > 0 && cat.spentToday > cat.safePerDay
                    let isExhausted = cat.totalBudget > 0 && cat.remainingBudget <= 0
                    let isUnderSafe = cat.remainingBudget < cat.safePerDay
                    let catColor: Color = (isOverToday || isExhausted) ? Palette.coral : (isUnderSafe ? Palette.yellow : Palette.green)
                    let catIcon: String = (isOverToday || isExhausted) ? "exclamationmark.circle" : (isUnderSafe ? "arrow.down.right" : "arrow.up.right")
                    let catText: String = isOverToday
                        ? "\(formatCompact(cat.spentToday - cat.safePerDay, code: currencyCode)) over daily"
                        : (isExhausted
                            ? "Budget exhausted"
                            : "\(formatCompact(cat.remainingBudget, code: currencyCode)) left of \(formatCompact(cat.totalBudget, code: currencyCode))")

                    HStack(spacing: 4) {
                        Image(systemName: catIcon)
                            .font(.system(size: 10, weight: .bold))
                        Text(catText)
                            .font(.cabin(size: 11, weight: .medium))
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(catColor)
                    .animation(.biloData, value: catText)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(safePerDay, code: currencyCode))
                            .font(.cabin(size: 20, weight: .bold))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                            .contentTransition(.numericText())
                            .animation(.biloData, value: safePerDay)
                        Text("/ day")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    HStack(spacing: 4) {
                        Image(systemName: statusIcon)
                            .font(.system(size: 10, weight: .bold))
                        Text(statusText)
                            .font(.cabin(size: 11, weight: .medium))
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(paceColor)
                    .animation(.biloData, value: statusText)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 15)
                .onEnded { value in
                    guard totalPages > 1 else { return }
                    if value.translation.width < -20 {
                        withAnimation(.biloTab) {
                            selectedIndex = (clampedIndex + 1) % totalPages
                        }
                    } else if value.translation.width > 20 {
                        withAnimation(.biloTab) {
                            selectedIndex = (clampedIndex - 1 + totalPages) % totalPages
                        }
                    }
                }
        )
        .onTapGesture {
            showingBreakdownSheet = true
        }
        .onChange(of: categories) { _, _ in
            if selectedIndex >= totalPages {
                selectedIndex = max(totalPages - 1, 0)
            }
        }
        .sheet(isPresented: $showingBreakdownSheet) {
            SafeToSpendBreakdownSheet(
                safePerDay: safePerDay,
                spentToday: spentToday,
                totalBudget: totalBudget,
                daysRemaining: daysRemaining,
                currencyCode: currencyCode,
                items: categories
            )
        }
    }
}

// MARK: - Upcoming Bills Compact Tile

struct UpcomingBillsBentoCard: View {
    let totalDue: Int
    let billCount: Int
    let earliestBill: FinanceBill?
    let currencyCode: String
    var windowDays: Int = UpcomingBillsWindow.defaultDays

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
                    Text("Upcoming · \(windowDays)d")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Text("\(billCount) due")
                    .font(.cabin(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(formatCurrency(totalDue, code: currencyCode))
                    .font(.cabin(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: totalDue)

                if let earliestBill {
                    HStack(spacing: 4) {
                        Text("Next: \(earliestBill.title)")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                        Text("· \(formatDueDate(earliestBill.dueDate))")
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                            .lineLimit(1)
                    }
                } else {
                    Text("No bills due soon")
                        .font(.cabin(size: 11, weight: .medium))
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

    private var hasActivity: Bool { income > 0 || expenses > 0 }
    private var isPositive: Bool { netAmount > 0 }

    private var savingsRate: Int {
        guard income > 0 else { return 0 }
        return Int(round(Double(netAmount) / Double(income) * 100))
    }

    private var netAmountText: String {
        guard hasActivity && netAmount != 0 else {
            return formatCurrency(0, code: currencyCode)
        }
        if netAmount > 0 {
            return "+\(formatCurrency(netAmount, code: currencyCode))"
        } else {
            return formatCurrency(netAmount, code: currencyCode)
        }
    }

    private var netAmountColor: Color {
        guard hasActivity && netAmount != 0 else {
            return Palette.muted
        }
        return netAmount > 0 ? Palette.green : Palette.coral
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cash flow")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if income > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: isPositive ? "arrow.up.right" : (netAmount < 0 ? "arrow.down.right" : "minus"))
                            .font(.system(size: 9, weight: .bold))
                        Text("\(savingsRate)% saved")
                            .font(.cabin(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(isPositive ? Palette.green : (netAmount < 0 ? Palette.coral : Palette.muted))
                }
            }

            Text(netAmountText)
                .font(.cabin(size: 20, weight: .bold))
                .foregroundStyle(netAmountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
                .contentTransition(.numericText())
                .animation(.biloData, value: netAmount)

            CashFlowRatioBar(income: income, expenses: expenses)
                .padding(.top, 2)

            HStack {
                Text("In \(formatCompact(income, code: currencyCode))")
                    .font(.cabin(size: 10, weight: .semibold))
                    .foregroundStyle(income > 0 ? Palette.green : Palette.muted)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Spacer(minLength: 4)
                Text("Out \(formatCompact(expenses, code: currencyCode))")
                    .font(.cabin(size: 10, weight: .semibold))
                    .foregroundStyle(expenses > 0 ? Palette.coral : Palette.muted)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .animation(.biloData, value: income)
            .animation(.biloData, value: expenses)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

private struct CashFlowRatioBar: View {
    let income: Int
    let expenses: Int

    private var hasIncome: Bool { income > 0 }
    private var hasExpenses: Bool { expenses > 0 }

    private var inFraction: Double {
        guard hasIncome && hasExpenses else { return hasIncome ? 1.0 : 0.0 }
        let total = Double(income + expenses)
        return min(max(Double(income) / total, 0.05), 0.95)
    }

    var body: some View {
        GeometryReader { proxy in
            if !hasIncome && !hasExpenses {
                Capsule()
                    .fill(Palette.line.opacity(0.40))
                    .frame(width: proxy.size.width)
            } else if hasIncome && !hasExpenses {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Palette.green, Palette.green.opacity(0.75)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width)
            } else if !hasIncome && hasExpenses {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Palette.coral.opacity(0.75), Palette.coral],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width)
            } else {
                let spacing: CGFloat = 2
                let availableWidth = max(proxy.size.width - spacing, 0)
                let greenWidth = availableWidth * inFraction
                let redWidth = max(availableWidth - greenWidth, 0)

                HStack(spacing: spacing) {
                    // Inflow segment (green)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Palette.green, Palette.green.opacity(0.75)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: greenWidth)

                    // Outflow segment (coral)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Palette.coral.opacity(0.75), Palette.coral],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: redWidth)
                }
            }
        }
        .frame(height: 5)
        .animation(.biloData, value: inFraction)
        .animation(.biloData, value: hasIncome)
        .animation(.biloData, value: hasExpenses)
    }
}

// MARK: - Net Worth Compact Tile

struct NetWorthBentoCard: View {
    let totalAssets: Int
    let accountCount: Int
    let currencyCode: String
    var history: [Int] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Net worth")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Text("\(accountCount) \(accountCount == 1 ? "account" : "accounts")")
                    .font(.cabin(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
            }

            Text(formatCurrency(totalAssets, code: currencyCode))
                .font(.cabin(size: 20, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
                .contentTransition(.numericText())
                .animation(.biloData, value: totalAssets)

            SparklineWave(history: history)
                .padding(.top, 4)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 18)
    }
}

private struct SparklineWave: View {
    let history: [Int]

    private var trend: NetWorthTrend {
        NetWorthHistoryCalculator.trend(for: history)
    }

    private var trendColor: Color {
        switch trend {
        case .up:
            return Palette.accent
        case .down:
            return Palette.coral
        case .flat:
            return Palette.muted
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let tint = trendColor
            let points = normalizedPoints(width: w, height: h)

            if points.count >= 2 && trend != .flat {
                Path { path in
                    path.move(to: points[0])
                    for i in 0..<(points.count - 1) {
                        let p0 = points[i]
                        let p1 = points[i + 1]
                        let dx = p1.x - p0.x
                        path.addCurve(
                            to: p1,
                            control1: CGPoint(x: p0.x + dx * 0.5, y: p0.y),
                            control2: CGPoint(x: p1.x - dx * 0.5, y: p1.y)
                        )
                    }
                }
                .stroke(
                    LinearGradient(
                        colors: [tint.opacity(0.35), tint],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                )

                if let lastPoint = points.last {
                    Circle()
                        .fill(tint)
                        .frame(width: 6, height: 6)
                        .shadow(color: tint == Palette.muted ? Color.clear : tint.opacity(0.8), radius: 4)
                        .position(lastPoint)
                }
            } else {
                // Flat or zero baseline
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.55))
                    path.addLine(to: CGPoint(x: max(w - 2, 0), y: h * 0.55))
                }
                .stroke(Palette.muted.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round))

                Circle()
                    .fill(Palette.muted)
                    .frame(width: 5, height: 5)
                    .position(x: max(w - 2, 0), y: h * 0.55)
            }
        }
        .frame(height: 26)
    }

    private func normalizedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard !history.isEmpty else { return [] }

        let minVal = history.min() ?? 0
        let maxVal = history.max() ?? 0
        let range = maxVal - minVal

        let topPadding: CGFloat = 4
        let bottomPadding: CGFloat = 4
        let usableHeight = max(height - topPadding - bottomPadding, 1)
        let usableWidth = max(width - 4, 1)

        guard range > 0, history.count > 1 else {
            return [
                CGPoint(x: 0, y: height * 0.55),
                CGPoint(x: usableWidth, y: height * 0.55)
            ]
        }

        let count = history.count
        return history.enumerated().map { index, val in
            let x = (CGFloat(index) / CGFloat(count - 1)) * usableWidth
            let normalized = CGFloat(val - minVal) / CGFloat(range)
            let y = height - bottomPadding - (normalized * usableHeight)
            return CGPoint(x: x, y: y)
        }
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
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(formatCurrency(totalExpenses, code: currencyCode))
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: totalExpenses)
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "cart")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.muted)
                    Text("No expenses logged yet this cycle")
                        .font(.cabin(size: 13, weight: .medium))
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
                                .font(.cabin(size: 13, weight: .medium))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            HStack(spacing: 6) {
                                Text("\(Int(round(item.percentage * 100)))%")
                                    .font(.cabin(size: 12, weight: .semibold))
                                    .foregroundStyle(item.color)
                                    .contentTransition(.numericText())
                                Text(formatCompact(item.amount, code: currencyCode))
                                    .font(.cabin(size: 12, weight: .medium))
                                    .foregroundStyle(Palette.muted)
                                    .contentTransition(.numericText())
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
        .animation(.biloData, value: totalExpenses)
    }
}

private struct CategoryProportionalBar: View {
    let items: [TopCategoryItem]

    var body: some View {
        GeometryReader { proxy in
            let total = proxy.size.width
            HStack(spacing: 2) {
                ForEach(items.prefix(4), id: \.name) { item in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(item.color)
                        .frame(width: max(total * item.percentage - 2, 6))
                }
            }
            .clipShape(Capsule())
            .animation(.biloData, value: items.map(\.amount))
        }
        .frame(height: 6)
    }
}
