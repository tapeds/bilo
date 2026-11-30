import SwiftUI
import SwiftData

private enum ActivityKind: Equatable {
    case expense
    case creditCharge
    case creditPayment
    case income
    case transfer
    case reimbursement

    var countsTowardCashSpent: Bool {
        self == .expense || self == .creditPayment
    }
}

private struct ActivityEntry: Identifiable {
    let transaction: FinanceTransaction
    var id: PersistentIdentifier { transaction.persistentModelID }
    let title: String
    let category: String
    let account: String
    let date: Date
    let amount: Double
    let personalAmount: Double
    let currencyCode: String
    let kind: ActivityKind
    let symbol: String
    let tint: Color
    let isSplit: Bool
    let splitBadgeText: String?
    let splitIsSettled: Bool
    let creditTagText: String?
}

private struct ActivityDayGroup: Identifiable {
    let date: Date
    let entries: [ActivityEntry]
    var id: Date { date }
}

struct ActivityView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var cycleDate = Date.now
    @State private var showingDatePicker = false
    @State private var adjustingCycleMonth: CycleMonth?
    @State private var selectedCycleYear = Calendar.current.component(.year, from: .now)
    @State private var selectedCycleMonth = Calendar.current.component(.month, from: .now)
    @State private var categoryFilter = "All categories"
    @State private var accountFilter = "All accounts"
    @State private var editingTransaction: FinanceTransaction?
    @Query private var preferences: [FinancePreferences]
    @Query private var savedTransactions: [FinanceTransaction]
    @Query private var savedCategories: [FinanceCategory]
    @Query private var savedSplits: [FinanceExpenseSplit]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedTransactions: [FinanceTransaction] {
        savedTransactions.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedCategories: [FinanceCategory] {
        savedCategories.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        activeWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    private var currentCycleMonth: CycleMonth {
        FinanceMonthCycle.cycleMonth(containing: cycleDate, rule: cycleRule)
    }

    private var cycleStart: Date {
        FinanceMonthCycle.startDate(for: currentCycleMonth, rule: cycleRule)
    }

    private var nextCycle: Date {
        FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule)
    }

    private var scopedSplits: [FinanceExpenseSplit] {
        savedSplits.scoped(to: activeWorkspace)
    }

    private var entries: [ActivityEntry] {
        let categoriesByName = Dictionary(scopedCategories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let splitsById = Dictionary(scopedSplits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let code = currencyCode
        return scopedTransactions.map { transaction in
            let isInitialBalance = transaction.title == "Initial balance"
            let isBalanceAdjustment = transaction.title == "Balance adjustment"

            let kind: ActivityKind = switch transaction.type {
            case "Income": .income
            case "Transfer": .transfer
            case "Reimbursement": .reimbursement
            case "CreditPayment": .creditPayment
            default: transaction.isCreditCharge ? .creditCharge : .expense
            }
            let category = categoriesByName[transaction.categoryName]

            let symbol: String
            let tint: Color
            let displayCategory: String

            if isInitialBalance {
                symbol = "slider.horizontal.3"
                tint = Palette.muted
                displayCategory = "Initial balance"
            } else if isBalanceAdjustment {
                symbol = "slider.horizontal.3"
                tint = Palette.muted
                displayCategory = "Adjustment"
            } else if kind == .reimbursement {
                symbol = "person.2.fill"
                tint = Palette.green
                displayCategory = "Reimbursement"
            } else if kind == .creditPayment {
                symbol = "creditcard.fill"
                tint = Palette.accent
                displayCategory = "Credit payment"
            } else {
                symbol = category?.icon ?? "tag.fill"
                tint = CategoryStyle.color(named: category?.colorName, categoryName: transaction.categoryName)
                displayCategory = transaction.categoryName
            }

            let creditTagText: String?
            if kind == .creditCharge {
                creditTagText = transaction.isInstallment ? "\(transaction.effectiveInstallmentMonths)x" : nil
            } else {
                creditTagText = nil
            }

            let linkedSplit = transaction.splitId.flatMap { splitsById[$0] }
            let isSplit = (kind == .expense || kind == .creditCharge) && linkedSplit != nil
            let splitBadgeText: String?
            let splitIsSettled: Bool
            if let split = linkedSplit, (kind == .expense || kind == .creditCharge) {
                splitIsSettled = split.isFullySettled
                if split.isFullySettled {
                    splitBadgeText = "Settled"
                } else {
                    let pending = split.unsettledParticipantCount
                    splitBadgeText = "\(pending) unpaid"
                }
            } else {
                splitBadgeText = nil
                splitIsSettled = false
            }

            return ActivityEntry(
                transaction: transaction,
                title: transaction.title,
                category: displayCategory,
                account: transaction.accountName,
                date: transaction.date,
                amount: transaction.amount,
                personalAmount: transaction.effectivePersonalAmount,
                currencyCode: code,
                kind: kind,
                symbol: symbol,
                tint: tint,
                isSplit: isSplit,
                splitBadgeText: splitBadgeText,
                splitIsSettled: splitIsSettled,
                creditTagText: creditTagText
            )
        }
    }

    private var filteredEntries: [ActivityEntry] {
        let start = cycleStart
        let end = nextCycle
        return entries.filter { entry in
            entry.date >= start && entry.date < end
                && (categoryFilter == "All categories" || entry.category == categoryFilter)
                && (accountFilter == "All accounts" || entry.account == accountFilter)
        }.sorted { $0.date > $1.date }
    }

    private var categories: [String] {
        ["All categories"] + Array(Set(scopedTransactions.map(\.categoryName).filter { !$0.isEmpty })).sorted()
    }
    private var accounts: [String] {
        ["All accounts"] + Array(Set(scopedTransactions.map(\.accountName).filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        let currentFiltered = filteredEntries
        let spent = currentFiltered.filter { $0.kind.countsTowardCashSpent }.reduce(0) { $0 + $1.personalAmount }
        let received = currentFiltered.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
        let groups = Dictionary(grouping: currentFiltered) { Calendar.current.startOfDay(for: $0.date) }
        let grouped = groups.keys.sorted(by: >).map { ActivityDayGroup(date: $0, entries: groups[$0] ?? []) }

        VStack(alignment: .leading, spacing: 20) {
            monthSelector
            totalsCard(spent: spent, received: received)
            filterBar
            if grouped.isEmpty {
                EmptyStateCard(icon: "arrow.left.arrow.right", message: "No activity yet")
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                VStack(alignment: .leading, spacing: 19) {
                    ForEach(grouped) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(group.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                                    .font(.cabin(size: 16, weight: .semibold)).foregroundStyle(Palette.muted)
                                Spacer()
                                let dailyExpenses = group.entries.filter { $0.kind.countsTowardCashSpent }.reduce(0) { $0 + $1.personalAmount }
                                Text("− \(dailyExpenses, format: .currency(code: currencyCode).precision(.fractionLength(0)))")
                                    .font(.cabin(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .contentTransition(.numericText())
                            }
                            .padding(.bottom, 5)
                            ForEach(group.entries) { entry in
                                Button {
                                    editingTransaction = entry.transaction
                                } label: {
                                    ActivityEntryRow(entry: entry)
                                }
                                .buttonStyle(.biloSpring(scale: 0.98))
                                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                            }
                        }
                        .transition(.opacity.combined(with: .offset(y: 4)))
                    }
                }
            }
        }
        .animation(.biloData, value: currentFiltered.map(\.id))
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
                        .font(.cabin(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Palette.card, in: Capsule())
                    }
                    .accessibilityIdentifier("activity.yearFilter")

                    Picker("Activity month cycle", selection: $selectedCycleMonth) {
                        ForEach(1...12, id: \.self) { month in
                            let date = cycleStart(year: selectedCycleYear, month: month)
                            Text(FinanceMonthCycle.title(for: date, rule: cycleRule))
                                .tag(month)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()

                    if activeWorkspace != nil {
                        let targetMonth = CycleMonth(year: selectedCycleYear, month: selectedCycleMonth)
                        Button {
                            showingDatePicker = false
                            adjustingCycleMonth = targetMonth
                        } label: {
                            Label(
                                cycleRule.hasOverride(for: targetMonth) ? "Edit custom start date" : "Adjust start date for this cycle",
                                systemImage: "calendar.badge.clock"
                            )
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.system)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Palette.accent.opacity(0.22), in: Capsule())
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
            if let workspace = activeWorkspace {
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
        .onAppear {
            FinanceLedger(modelContext: modelContext).syncDueBills()
        }
    }

    private var monthSelector: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 38, height: 38)
                    .biloCard(cornerRadius: 19, strokeOpacity: 0.18)
            }
            .buttonStyle(.biloSpring(scale: 0.92))
            .frame(height: 38)
            .accessibilityLabel("Previous activity cycle")

            Spacer(minLength: 8)

            Button {
                selectedCycleYear = currentCycleMonth.year
                selectedCycleMonth = currentCycleMonth.month
                showingDatePicker = true
            } label: {
                HStack(spacing: 5) {
                    Text(compactCycleTitle)
                        .font(.cabin(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .animation(.biloSelection, value: compactCycleTitle)
                    if cycleRule.hasOverride(for: currentCycleMonth) {
                        Circle()
                            .fill(Palette.system)
                            .frame(width: 5, height: 5)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 38)
                .biloCard(cornerRadius: 19, strokeOpacity: 0.18)
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .frame(height: 38)
            .accessibilityLabel("Choose activity month cycle. Current cycle: \(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule, includeYear: true))")
            .accessibilityIdentifier("activity.datePicker")

            Spacer(minLength: 8)

            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 38, height: 38)
                    .biloCard(cornerRadius: 19, strokeOpacity: 0.18)
            }
            .buttonStyle(.biloSpring(scale: 0.92))
            .frame(height: 38)
            .accessibilityLabel("Next activity cycle")
        }
        .padding(.horizontal, 2)
    }

    private var compactCycleTitle: String {
        let end = FinanceMonthCycle.end(after: cycleStart, rule: cycleRule)
        let startDate = cycleStart.formatted(.dateTime.month(.abbreviated).day())
        let endDate = end.formatted(.dateTime.month(.abbreviated).day())
        let startYear = Calendar.current.component(.year, from: cycleStart)
        let endYear = Calendar.current.component(.year, from: end)
        if startYear == endYear {
            return "\(startDate) – \(endDate) \(String(endYear))"
        }
        return "\(startDate) \(String(startYear)) – \(endDate) \(String(endYear))"
    }

    private func totalsCard(spent: Double, received: Double) -> some View {
        HStack(spacing: 0) {
            ActivityTotal(title: "Spent", amount: spent, symbol: "arrow.up.right", color: Palette.coral, currencyCode: currencyCode)
            Rectangle().fill(Palette.line).frame(width: 1, height: 37).padding(.horizontal, 14)
            ActivityTotal(title: "Received", amount: received, symbol: "arrow.down.left", color: Palette.green, currencyCode: currencyCode)
        }
        .padding(17)
        .biloCard(cornerRadius: 18)
    }

    private var filterBar: some View {
        HStack(spacing: 9) {
            filterMenu(title: categoryFilter, options: categories) { selection in
                withAnimation(.biloSelection) { categoryFilter = selection }
            }
            filterMenu(title: accountFilter, options: accounts) { selection in
                withAnimation(.biloSelection) { accountFilter = selection }
            }
        }
    }

    private func filterMenu(title: String, options: [String], selection: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in Button(option) { selection(option) } }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: title.hasPrefix("All categories") || categories.contains(title) ? "tag" : "creditcard")
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .font(.cabin(size: 14, weight: .medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 11).padding(.vertical, 10)
            .background(Palette.card, in: Capsule())
            .animation(.biloSelection, value: title)
        }
        .accessibilityIdentifier(title == "All categories" || categories.contains(title) ? "activity.categoryFilter" : "activity.accountFilter")
    }

    private func shiftMonth(_ offset: Int) {
        withAnimation(.biloSelection) {
            let target = currentCycleMonth.offset(by: offset)
            cycleDate = FinanceMonthCycle.startDate(for: target, rule: cycleRule)
        }
    }

    private func cycleStart(year: Int, month: Int) -> Date {
        FinanceMonthCycle.startDate(for: CycleMonth(year: year, month: month), rule: cycleRule)
    }
}

private struct ActivityTotal: View {
    let title: String
    let amount: Double
    let symbol: String
    let color: Color
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.cabin(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
                Text(MoneyFormatter.formatCurrency(amount, code: currencyCode))
                    .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: amount)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ActivityEntryRow: View {
    let entry: ActivityEntry

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [entry.tint.opacity(0.24), entry.tint.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(entry.tint.opacity(0.20), lineWidth: 1)
                    )
                    .frame(width: 39, height: 39)

                Image(systemName: entry.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(entry.tint)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title).font(.cabin(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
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
                .font(.cabin(size: 13, weight: .medium))
                .lineLimit(1)
            }
            Spacer(minLength: 5)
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
                    .foregroundStyle(amountColor)
                    .lineLimit(1).minimumScaleFactor(0.75)

                if entry.isSplit {
                    Text("Paid \(MoneyFormatter.formatCompactCurrency(entry.amount, code: entry.currencyCode))")
                        .font(.cabin(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(13)
        .biloCard(cornerRadius: 18)
    }
}

#Preview {
    ActivityView().padding().background(Palette.paper)
}
