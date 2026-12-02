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
    MoneyFormatter.formatCurrency(amount, code: code)
}

private func formatCompact(_ amount: Int, code: String) -> String {
    MoneyFormatter.formatCompactCurrency(amount, code: code)
}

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
        selectedIndex.clamped(to: 0...max(totalPages - 1, 0))
    }

    private var isCategorySelected: Bool {
        clampedIndex > 0 && (clampedIndex - 1) < categories.count
    }

    private var currentCategory: CategorySafeToSpendItem? {
        isCategorySelected ? categories[clampedIndex - 1] : nil
    }

    private var overallStatus: SafeToSpendStatus {
        SafeToSpendStatus.evaluate(
            totalBudget: totalBudget,
            safePerDay: safePerDay,
            spentToday: spentToday
        )
    }

    private var activeAmount: Int {
        currentCategory?.safePerDay ?? safePerDay
    }

    private var activeStatusIcon: String {
        if let cat = currentCategory {
            return SafeToSpendStatus.evaluate(
                totalBudget: cat.totalBudget,
                safePerDay: cat.safePerDay,
                spentToday: cat.spentToday,
                remainingBudget: cat.remainingBudget
            ).icon
        }
        return overallStatus.icon
    }

    private var activeStatusColor: Color {
        if let cat = currentCategory {
            return SafeToSpendStatus.evaluate(
                totalBudget: cat.totalBudget,
                safePerDay: cat.safePerDay,
                spentToday: cat.spentToday,
                remainingBudget: cat.remainingBudget
            ).color
        }
        return overallStatus.color
    }

    private var activeStatusText: String {
        if let cat = currentCategory {
            let catStatus = SafeToSpendStatus.evaluate(
                totalBudget: cat.totalBudget,
                safePerDay: cat.safePerDay,
                spentToday: cat.spentToday,
                remainingBudget: cat.remainingBudget
            )
            return switch catStatus {
            case .overToday(let over):
                "\(formatCompact(over, code: currencyCode)) over daily"
            case .exhausted:
                "Budget exhausted"
            default:
                "\(formatCompact(cat.remainingBudget, code: currencyCode)) left of \(formatCompact(cat.totalBudget, code: currencyCode))"
            }
        }
        return overallStatus.label(currencyCode: currencyCode)
    }

    var body: some View {
        Button {
            showingBreakdownSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if let cat = currentCategory {
                        Image(systemName: cat.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(cat.color)
                        Text("Safe to spend · \(cat.name)")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    } else {
                        Text("Safe to spend today")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                    }

                    Spacer()

                    if totalPages > 1 {
                        HStack(spacing: 4) {
                            ForEach(0..<totalPages, id: \.self) { idx in
                                Circle()
                                    .fill(idx == clampedIndex ? Palette.ink : Palette.muted.opacity(0.35))
                                    .frame(width: idx == clampedIndex ? 5 : 4, height: idx == clampedIndex ? 5 : 4)
                            }
                        }
                        .animation(.biloSelection, value: clampedIndex)
                    } else {
                        Text("Track")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(activeAmount, code: currencyCode))
                            .font(.cabin(size: 24, weight: .bold))
                            .monospacedDigit()
                            .tracking(-0.4)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .contentTransition(.numericText())
                            .animation(.biloData, value: activeAmount)

                        Text("/ day")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    Spacer(minLength: 6)

                    if currentCategory != nil || overallStatus != .noBudget {
                        HStack(spacing: 4) {
                            Image(systemName: activeStatusIcon)
                                .font(.system(size: 10, weight: .bold))
                            Text(activeStatusText)
                                .font(.cabin(size: 12, weight: .semibold))
                                .lineLimit(1)
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(activeStatusColor)
                        .animation(.biloData, value: activeStatusText)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .biloCard(cornerRadius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloSpring(scale: 0.99))
        .accessibilityElement(children: .combine)
        .accessibilityHint(totalPages > 1 ? "Tap for breakdown or swipe to switch tracked categories" : "Tap for safe to spend breakdown")
        .accessibilityAdjustableAction { direction in
            guard totalPages > 1 else { return }
            withAnimation(.biloTab) {
                switch direction {
                case .increment:
                    selectedIndex = (clampedIndex + 1) % totalPages
                case .decrement:
                    selectedIndex = (clampedIndex - 1 + totalPages) % totalPages
                @unknown default:
                    break
                }
            }
        }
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

struct UpcomingBillsBentoCard: View {
    let totalDue: Int
    let billCount: Int
    let earliestBill: FinanceBill?
    var earliestTitle: String? = nil
    var earliestDueDate: Date? = nil
    let currencyCode: String
    var windowDays: Int = UpcomingBillsWindow.defaultDays

    private var resolvedEarliestTitle: String? {
        earliestTitle ?? earliestBill?.title
    }

    private var resolvedEarliestDueDate: Date? {
        earliestDueDate ?? earliestBill?.dueDate
    }

    private var isEarliestOverdue: Bool {
        guard let due = resolvedEarliestDueDate else { return false }
        let calendar = Calendar.current
        return calendar.startOfDay(for: due) < calendar.startOfDay(for: .now)
    }

    private func formatDueDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let now = calendar.startOfDay(for: .now)
        let due = calendar.startOfDay(for: date)
        if due < now {
            return "Overdue"
        }
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInTomorrow(date) {
            return "Tomorrow"
        }
        let days = calendar.dateComponents([.day], from: now, to: due).day ?? 0
        if days > 1 && days <= 7 {
            return "in \(days)d"
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Upcoming · \(windowDays)d")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    if billCount > 0 {
                        Text("\(billCount) due")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                if let nextTitle = resolvedEarliestTitle, let nextDate = resolvedEarliestDueDate {
                    HStack(spacing: 4) {
                        Text("Next: \(nextTitle)")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                        Text("· \(formatDueDate(nextDate))")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(isEarliestOverdue ? Palette.coral : Palette.accent)
                            .lineLimit(1)
                    }
                } else {
                    Text("No bills due soon")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Text(formatCurrency(totalDue, code: currencyCode))
                .font(.cabin(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(totalDue > 0 ? Palette.ink : Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
                .animation(.biloData, value: totalDue)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct CashFlowBentoCard: View {
    let netAmount: Int
    let income: Int
    let expenses: Int
    let currencyCode: String

    private var hasActivity: Bool { income > 0 || expenses > 0 }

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
        guard hasActivity else { return Palette.muted }
        return SemanticTone.signedColor(for: netAmount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cash flow")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)

                    HStack(spacing: 6) {
                        Text("In \(formatCompact(income, code: currencyCode))")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(income > 0 ? Palette.green : Palette.muted)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                        Text("·")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted.opacity(0.5))
                        Text("Out \(formatCompact(expenses, code: currencyCode))")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(expenses > 0 ? Palette.coral : Palette.muted)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    }
                    .animation(.biloData, value: income)
                    .animation(.biloData, value: expenses)
                }

                Spacer(minLength: 8)

                Text(netAmountText)
                    .font(.cabin(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(netAmountColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: netAmount)
            }

            if hasActivity {
                CashFlowRatioBar(income: income, expenses: expenses)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
        return (Double(income) / total).clamped(to: 0.05...0.95)
    }

    var body: some View {
        GeometryReader { proxy in
            if !hasIncome && !hasExpenses {
                Capsule()
                    .fill(Palette.line.opacity(0.40))
                    .frame(width: proxy.size.width)
            } else if hasIncome && !hasExpenses {
                Capsule()
                    .fill(Palette.green)
                    .frame(width: proxy.size.width)
            } else if !hasIncome && hasExpenses {
                Capsule()
                    .fill(Palette.coral)
                    .frame(width: proxy.size.width)
            } else {
                let spacing: CGFloat = 2
                let availableWidth = max(proxy.size.width - spacing, 0)
                let greenWidth = availableWidth * inFraction
                let redWidth = max(availableWidth - greenWidth, 0)

                HStack(spacing: spacing) {
                    Capsule()
                        .fill(Palette.green)
                        .frame(width: greenWidth)

                    Capsule()
                        .fill(Palette.coral)
                        .frame(width: redWidth)
                }
            }
        }
        .frame(height: 3)
        .animation(.biloData, value: inFraction)
        .animation(.biloData, value: hasIncome)
        .animation(.biloData, value: hasExpenses)
    }
}

struct NetWorthBentoCard: View {
    let totalAssets: Int
    let accountCount: Int
    let currencyCode: String
    var history: [Int] = []

    private var trend: NetWorthTrend {
        NetWorthHistoryCalculator.trend(for: history)
    }

    private var trendLabel: String? {
        switch trend {
        case .up: return "Trending up"
        case .down: return "Trending down"
        case .flat: return nil
        }
    }

    private var trendColor: Color {
        switch trend {
        case .up: return Palette.green
        case .down: return Palette.coral
        case .flat: return Palette.muted
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Net worth")
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)

                HStack(spacing: 5) {
                    Text("\(accountCount) \(accountCount == 1 ? "account" : "accounts")")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .contentTransition(.numericText())

                    if let trendLabel {
                        Text("·")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted.opacity(0.5))
                        Text(trendLabel)
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(trendColor)
                    }
                }
            }

            Spacer(minLength: 8)

            Text(formatCurrency(totalAssets, code: currencyCode))
                .font(.cabin(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
                .animation(.biloData, value: totalAssets)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct TopCategoriesBentoCard: View {
    let items: [TopCategoryItem]
    let totalExpenses: Int
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Top spending")
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(formatCurrency(totalExpenses, code: currencyCode))
                    .font(.cabin(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: totalExpenses)
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "cart")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                    Text("No expenses logged yet this cycle")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.vertical, 4)
            } else {
                CategoryProportionalBar(items: items)

                VStack(spacing: 9) {
                    ForEach(items.prefix(4)) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(item.color)
                                .frame(width: 16)
                            Text(item.name)
                                .font(.cabin(size: 13, weight: .medium))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            HStack(spacing: 8) {
                                Text("\(Int(round(item.percentage * 100)))%")
                                    .font(.cabin(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(item.color)
                                    .contentTransition(.numericText())
                                Text(formatCompact(item.amount, code: currencyCode))
                                    .font(.cabin(size: 12, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.muted)
                                    .contentTransition(.numericText())
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .biloCard(cornerRadius: 14)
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
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(item.color)
                        .frame(width: max(total * item.percentage - 2, 4))
                }
            }
            .clipShape(Capsule())
            .animation(.biloData, value: items.map(\.amount))
        }
        .frame(height: 4)
    }
}
