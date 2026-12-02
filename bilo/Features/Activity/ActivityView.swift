import SwiftUI
import SwiftData

struct ActivityView: View {
    let snapshot: WorkspaceSnapshot
    let fallbackStartDay: Int

    @State private var cycleDate = Date.now
    @State private var showingDatePicker = false
    @State private var adjustingCycleMonth: CycleMonth?
    @State private var selectedCycleYear = Calendar.current.component(.year, from: .now)
    @State private var selectedCycleMonth = Calendar.current.component(.month, from: .now)
    @State private var categoryFilter = ActivityFeedProjection.allCategoriesFilter
    @State private var accountFilter = ActivityFeedProjection.allAccountsFilter
    @State private var editingTransaction: FinanceTransaction?

    var body: some View {
        let feed = snapshot.activityFeed(
            for: cycleDate,
            categoryFilter: categoryFilter,
            accountFilter: accountFilter
        )

        VStack(alignment: .leading, spacing: 18) {
            monthSelector(feed: feed)
            totalsStrip(spent: feed.spent, received: feed.received)
            filterBar(feed: feed)
            if feed.dayGroups.isEmpty {
                EmptyStateCard(icon: "arrow.left.arrow.right", message: "No activity yet")
                    .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(feed.dayGroups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(group.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                Spacer()
                                Text("− \(group.dailyExpenses, format: .currency(code: snapshot.currencyCode).precision(.fractionLength(0)))")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.muted)
                                    .contentTransition(.numericText())
                            }
                            .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                                    if index > 0 {
                                        Rectangle()
                                            .fill(Palette.hairline)
                                            .frame(height: 1)
                                            .padding(.leading, 48)
                                    }

                                    Button {
                                        editingTransaction = entry.transaction
                                    } label: {
                                        ActivityEntryRow(entry: entry)
                                    }
                                    .buttonStyle(.biloRow)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .biloCard(cornerRadius: 14)
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
        .animation(.biloData, value: feed.entries.map(\.id))
        .sheet(isPresented: $showingDatePicker) {
            NavigationStack {
                VStack(spacing: 8) {
                    Menu {
                        ForEach((Calendar.current.component(.year, from: .now) - 20)...(Calendar.current.component(.year, from: .now) + 5), id: \.self) { year in
                            Button {
                                selectedCycleYear = year
                            } label: {
                                if selectedCycleYear == year {
                                    Label(String(year), systemImage: "checkmark")
                                } else {
                                    Text(String(year))
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("Year: " + String(selectedCycleYear))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Palette.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
                    }
                    .accessibilityIdentifier("activity.yearFilter")

                    Picker("Activity month cycle", selection: $selectedCycleMonth) {
                        ForEach(1...12, id: \.self) { month in
                            let date = cycleStart(year: selectedCycleYear, month: month)
                            Text(FinanceMonthCycle.title(for: date, rule: snapshot.cycleRule))
                                .tag(month)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()

                    if snapshot.workspace != nil {
                        let targetMonth = CycleMonth(year: selectedCycleYear, month: selectedCycleMonth)
                        Button {
                            showingDatePicker = false
                            adjustingCycleMonth = targetMonth
                        } label: {
                            Label(
                                snapshot.cycleRule.hasOverride(for: targetMonth) ? "Edit custom start date" : "Adjust start date for this cycle",
                                systemImage: "calendar.badge.clock"
                            )
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Palette.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.biloSpring(scale: 0.96))
                        .accessibilityIdentifier("activity.adjustCycleStartButton")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.paper)
                .navigationTitle("Choose month cycle")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingDatePicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            withAnimation(.biloSelection) {
                                cycleDate = cycleStart(year: selectedCycleYear, month: selectedCycleMonth)
                            }
                            showingDatePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.height(360)])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $adjustingCycleMonth) { cm in
            if let workspace = snapshot.workspace {
                AdjustCycleDateSheet(
                    workspace: workspace,
                    cycleMonth: cm,
                    fallbackStartDay: fallbackStartDay
                )
            }
        }
        .sheet(item: $editingTransaction) { tx in
            TransactionEditorSheet(transaction: tx)
        }
    }

    private func monthSelector(feed: ActivityFeedProjection) -> some View {
        HStack {
            Button { shiftMonth(-1, from: feed.cycleMonth) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .biloCard(cornerRadius: 22)
            }
            .buttonStyle(.biloSpring(scale: 0.92))
            .accessibilityLabel("Previous activity cycle")

            Spacer(minLength: 8)

            Button {
                selectedCycleYear = feed.cycleMonth.year
                selectedCycleMonth = feed.cycleMonth.month
                showingDatePicker = true
            } label: {
                HStack(spacing: 5) {
                    Text(feed.compactCycleTitle)
                        .font(.cabin(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .animation(.biloSelection, value: feed.compactCycleTitle)
                    if snapshot.cycleRule.hasOverride(for: feed.cycleMonth) {
                        Circle()
                            .fill(Palette.ink)
                            .frame(width: 4, height: 4)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .biloCard(cornerRadius: 22)
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .accessibilityLabel("Choose activity month cycle. Current cycle: \(FinanceMonthCycle.title(for: feed.cycleStart, rule: snapshot.cycleRule, includeYear: true))")
            .accessibilityIdentifier("activity.datePicker")

            Spacer(minLength: 8)

            Button { shiftMonth(1, from: feed.cycleMonth) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .biloCard(cornerRadius: 22)
            }
            .buttonStyle(.biloSpring(scale: 0.92))
            .accessibilityLabel("Next activity cycle")
        }
    }

    private func totalsStrip(spent: Double, received: Double) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                ActivityTotal(title: "Spent", amount: spent, symbol: "arrow.up.right", color: Palette.coral, currencyCode: snapshot.currencyCode)
                Rectangle()
                    .fill(Palette.hairline)
                    .frame(width: 1, height: 34)
                    .padding(.horizontal, 14)
                ActivityTotal(title: "Received", amount: received, symbol: "arrow.down.left", color: Palette.green, currencyCode: snapshot.currencyCode)
            }
            .padding(.horizontal, 4)

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
        }
    }

    private func filterBar(feed: ActivityFeedProjection) -> some View {
        HStack(spacing: 8) {
            filterMenu(title: categoryFilter, options: feed.categories, isCategory: true) { selection in
                withAnimation(.biloSelection) { categoryFilter = selection }
            }
            filterMenu(title: accountFilter, options: feed.accounts, isCategory: false) { selection in
                withAnimation(.biloSelection) { accountFilter = selection }
            }
        }
    }

    private func filterMenu(title: String, options: [String], isCategory: Bool, selection: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in Button(option) { selection(option) } }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isCategory ? "tag" : "creditcard")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .font(.cabin(size: 13, weight: .medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Palette.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
            .animation(.biloSelection, value: title)
        }
        .accessibilityIdentifier(isCategory ? "activity.categoryFilter" : "activity.accountFilter")
    }

    private func shiftMonth(_ offset: Int, from current: CycleMonth) {
        withAnimation(.biloSelection) {
            let target = current.offset(by: offset)
            cycleDate = FinanceMonthCycle.startDate(for: target, rule: snapshot.cycleRule)
        }
    }

    private func cycleStart(year: Int, month: Int) -> Date {
        FinanceMonthCycle.startDate(for: CycleMonth(year: year, month: month), rule: snapshot.cycleRule)
    }
}

private struct ActivityTotal: View {
    let title: String
    let amount: Double
    let symbol: String
    let color: Color
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.cabin(size: 12, weight: .medium))
                .foregroundStyle(Palette.muted)
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text(MoneyFormatter.formatCurrency(amount, code: currencyCode))
                    .font(.cabin(size: 19, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: amount)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ActivityEntryRow: View {
    let entry: ActivityEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(entry.tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.cabin(size: 15, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                let subtitle = entry.category.isEmpty
                    ? entry.account
                    : (entry.account.isEmpty ? entry.category : "\(entry.category) · \(entry.account)")
                HStack(spacing: 4) {
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .foregroundStyle(Palette.muted)
                    }
                    if let creditTag = entry.creditTagText {
                        if !subtitle.isEmpty {
                            Text("·")
                                .foregroundStyle(Palette.muted)
                        }
                        Text(creditTag)
                            .foregroundStyle(Palette.yellow)
                    }
                    if let status = entry.splitBadgeText {
                        if !subtitle.isEmpty || entry.creditTagText != nil {
                            Text("·")
                                .foregroundStyle(Palette.muted)
                        }
                        Text(status)
                            .foregroundStyle(entry.splitIsSettled ? Palette.green : Palette.yellow)
                    }
                }
                .font(.cabin(size: 12, weight: .medium))
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                let prefix = switch entry.kind {
                case .income, .reimbursement: "+"
                case .transfer: "↔"
                case .expense, .creditPayment: "−"
                case .creditCharge: ""
                }
                let displayAmount = entry.isSplit ? entry.personalAmount : entry.amount
                let amountColor: Color = switch entry.kind {
                case .reimbursement: Palette.green
                case .creditCharge: Palette.muted
                default: Palette.ink
                }
                Text(prefix.isEmpty
                     ? MoneyFormatter.formatCurrency(displayAmount, code: entry.currencyCode)
                     : "\(prefix) \(MoneyFormatter.formatCurrency(displayAmount, code: entry.currencyCode))")
                    .font(.cabin(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if entry.isSplit {
                    Text("Paid \(MoneyFormatter.formatCompactCurrency(entry.amount, code: entry.currencyCode))")
                        .font(.cabin(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

#Preview {
    ActivityView(
        snapshot: WorkspaceSnapshot.build(workspace: nil, preferences: nil),
        fallbackStartDay: 1
    )
    .padding()
    .background(Palette.paper)
}
