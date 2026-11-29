import SwiftUI
import SwiftData

struct BillsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var displayedCycleDate = Date.now
    @State private var selectedDate: Date?
    @State private var editingBill: FinanceBill?
    @State private var selectedCreditAccount: FinanceAccount?

    @Query private var preferences: [FinancePreferences]
    @Query(sort: \FinanceBill.dueDate) private var savedBills: [FinanceBill]
    @Query private var savedCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var savedTransactions: [FinanceTransaction]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @AppStorage(UpcomingBillsWindow.storageKey) private var upcomingWindowDays: Int = UpcomingBillsWindow.defaultDays

    private var activeUpcomingDays: Int {
        UpcomingBillsWindow.normalizedDays(upcomingWindowDays)
    }

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedBills: [FinanceBill] { savedBills.scoped(to: activeWorkspace) }
    private var scopedCategories: [FinanceCategory] { savedCategories.scoped(to: activeWorkspace) }
    private var scopedAccounts: [FinanceAccount] { savedAccounts.scoped(to: activeWorkspace) }
    private var scopedTransactions: [FinanceTransaction] { savedTransactions.scoped(to: activeWorkspace) }

    private var allCreditObligations: [UpcomingCreditObligation] {
        CreditAccountCalculator.allActiveObligations(accounts: scopedAccounts, transactions: scopedTransactions)
    }

    private var upcomingCreditObligations: [UpcomingCreditObligation] {
        CreditAccountCalculator.upcomingObligations(accounts: scopedAccounts, transactions: scopedTransactions, days: activeUpcomingDays)
    }

    private var cycleRule: CycleRule {
        WorkspaceManager.resolvedCycleRule(workspace: activeWorkspace, preferences: preferences.first)
    }
    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: activeWorkspace, preferences: preferences.first)
    }
    private var currencyLocale: Locale { MoneyFormatter.locale(for: currencyCode) }

    private var billCountsByDay: [Date: Int] {
        let calendar = Calendar.current
        var counts: [Date: Int] = [:]
        for bill in scopedBills {
            counts[calendar.startOfDay(for: bill.dueDate), default: 0] += 1
        }
        for obligation in allCreditObligations {
            counts[calendar.startOfDay(for: obligation.dueDate), default: 0] += 1
        }
        return counts
    }

    private var mondayCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }

    private var currentCycleMonth: CycleMonth {
        FinanceMonthCycle.cycleMonth(containing: displayedCycleDate, rule: cycleRule, calendar: mondayCalendar)
    }

    private var cycleStart: Date {
        FinanceMonthCycle.startDate(for: currentCycleMonth, rule: cycleRule, calendar: mondayCalendar)
    }

    private func symbolFor(category: String) -> String {
        if let matched = scopedCategories.first(where: { $0.name.lowercased() == category.lowercased() }) {
            return matched.icon
        }
        let icon = CategoryStyle.fallbackIcon(forCategoryName: category)
        return icon == "tag.fill" ? "calendar.badge.clock" : icon
    }

    private var upcomingBills: [FinanceBill] {
        UpcomingBillsWindow.filter(scopedBills, days: activeUpcomingDays)
    }

    private var selectedDayBills: [FinanceBill] {
        guard let selectedDate else { return [] }
        let calendar = Calendar.current
        return scopedBills.filter { bill in
            calendar.isDate(bill.dueDate, inSameDayAs: selectedDate)
        }
    }

    private var selectedDayCreditObligations: [UpcomingCreditObligation] {
        guard let selectedDate else { return [] }
        let calendar = Calendar.current
        return allCreditObligations.filter { obligation in
            calendar.isDate(obligation.dueDate, inSameDayAs: selectedDate)
        }
    }

    private var calendarDays: [Date?] {
        let calendar = mondayCalendar
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule, calendar: calendar)
        let cycleLength = calendar.dateComponents([.day], from: cycleStart, to: nextCycle).day ?? 0
        let weekday = calendar.component(.weekday, from: cycleStart)
        let firstWeekday = calendar.firstWeekday
        let leadingDays = (weekday - firstWeekday + 7) % 7
        let dates = (0..<cycleLength).compactMap { calendar.date(byAdding: .day, value: $0, to: cycleStart) }.map(Optional.some)
        let cells = Array(repeating: nil, count: leadingDays) + dates
        let trailingDays = (7 - cells.count % 7) % 7
        return cells + Array(repeating: nil, count: trailingDays)
    }

    var body: some View {
        let upcoming = upcomingBills
        let upcomingCredit = upcomingCreditObligations
        VStack(alignment: .leading, spacing: 20) {
            calendarCard
            nextDueSummary(upcoming, creditObligations: upcomingCredit)
            timeline(upcoming, creditObligations: upcomingCredit)
        }
        .onAppear {
            BillSyncService.syncDueBills(modelContext: modelContext)
        }
        .sheet(item: $editingBill) { bill in
            BillEditorSheet(bill: bill)
        }
        .sheet(item: $selectedCreditAccount) { account in
            CreditAccountDetailSheet(account: account)
        }
    }

    private var calendarCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(FinanceMonthCycle.title(for: cycleStart, rule: cycleRule, calendar: mondayCalendar))
                    .font(.cabin(size: 22, weight: .semibold)).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloSelection, value: cycleStart)
                Spacer()
                Button { shiftCalendarMonth(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .biloCard(cornerRadius: 22, strokeOpacity: 0.18)
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Previous bills month")
                Button { shiftCalendarMonth(1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .biloCard(cornerRadius: 22, strokeOpacity: 0.18)
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Next bills month")
            }
            .padding(.horizontal, 2)

            let allWeekdays = Calendar.current.veryShortStandaloneWeekdaySymbols
            let weekdays = Array(allWeekdays.dropFirst()) + [allWeekdays[0]]
            let countsByDay = billCountsByDay
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                    Text(day.capitalized).font(.cabin(size: 12, weight: .bold)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
                }
                ForEach(Array(calendarDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        calendarDay(date, billCount: countsByDay[Calendar.current.startOfDay(for: date)] ?? 0)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 22)
    }

    private func calendarDay(_ date: Date, billCount: Int) -> some View {
        let isSelected = selectedDate.map { Calendar.current.isDate(date, inSameDayAs: $0) } ?? false
        let isToday = Calendar.current.isDateInToday(date)
        let hasBill = billCount > 0
        let ringColor: Color = isSelected ? Palette.system : (isToday ? Palette.accent : .clear)
        return Button {
            withAnimation(.biloSelection) {
                if selectedDate.map({ Calendar.current.isDate(date, inSameDayAs: $0) }) == true {
                    selectedDate = nil
                } else {
                    selectedDate = Calendar.current.startOfDay(for: date)
                }
            }
        } label: {
            Text(date.formatted(.dateTime.day()))
                .font(.cabin(size: 16, weight: isSelected || hasBill ? .semibold : .regular))
                .foregroundStyle(isSelected ? Palette.paper : Palette.ink)
                .frame(width: 34, height: 34)
                .background {
                    Circle().fill(
                        isSelected ? Palette.system :
                            hasBill ? Palette.accent.opacity(0.32) : Color.clear
                    )
                }
                .overlay {
                    Circle().stroke(ringColor, lineWidth: isSelected ? 2 : 1)
                }
                .scaleEffect(isSelected ? 1.05 : 1.0)
                .animation(.biloSelection, value: isSelected)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.biloSpring(scale: 0.90))
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (hasBill ? (billCount == 1 ? ", 1 bill due" : ", \(billCount) bills due") : ""))
    }

    private func nextDueSummary(_ upcoming: [FinanceBill], creditObligations: [UpcomingCreditObligation]) -> some View {
        let totalCount = upcoming.count + creditObligations.count
        let totalUpcoming = upcoming.reduce(0) { $0 + $1.amount } + creditObligations.reduce(0) { $0 + $1.amount }
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Next \(activeUpcomingDays) days").font(.cabin(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                Text("\(totalCount) \(totalCount == 1 ? "payment" : "payments") due")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
            }
            Spacer()
            Text(totalUpcoming, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.8)
                .contentTransition(.numericText())
                .animation(.biloData, value: totalUpcoming)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .biloCard(cornerRadius: 18)
    }

    private func timeline(_ upcoming: [FinanceBill], creditObligations: [UpcomingCreditObligation]) -> some View {
        let visibleBills = selectedDate == nil ? upcoming : selectedDayBills
        let visibleCredits = selectedDate == nil ? creditObligations : selectedDayCreditObligations
        let isEmpty = visibleBills.isEmpty && visibleCredits.isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Coming up").font(.cabin(size: 18, weight: .semibold)).foregroundStyle(Palette.ink)
                Spacer()
            }
            if let selectedDate {
                Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.cabin(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                    .transition(.opacity.combined(with: .offset(y: -2)))
            }
            Group {
                if isEmpty {
                    EmptyStateCard(
                        icon: "calendar",
                        message: selectedDate == nil ? "No bills coming up" : "No bills on this day"
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    VStack(spacing: 10) {
                        ForEach(visibleCredits) { obligation in
                            Button {
                                selectedCreditAccount = obligation.account
                            } label: {
                                TimelineCreditRow(
                                    obligation: obligation,
                                    currencyCode: currencyCode,
                                    currencyLocale: currencyLocale
                                )
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                        ForEach(visibleBills) { bill in
                            Button {
                                editingBill = bill
                            } label: {
                                TimelineBillRow(
                                    bill: bill,
                                    currencyCode: currencyCode,
                                    currencyLocale: currencyLocale,
                                    symbol: symbolFor(category: bill.categoryName)
                                )
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                    }
                }
            }
            .animation(.biloData, value: visibleBills.map(\.persistentModelID))
            .animation(.biloData, value: visibleCredits.map(\.id))
            .animation(.biloSelection, value: selectedDate)
        }
    }

    private func shiftCalendarMonth(_ offset: Int) {
        withAnimation(.biloSelection) {
            let target = currentCycleMonth.offset(by: offset)
            displayedCycleDate = FinanceMonthCycle.startDate(for: target, rule: cycleRule, calendar: mondayCalendar)
        }
    }
}

private struct TimelineBillRow: View {
    let bill: FinanceBill
    let currencyCode: String
    let currencyLocale: Locale
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(bill.dueDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.cabin(size: 12, weight: .bold)).tracking(0.7).foregroundStyle(Palette.muted)
                Text(bill.dueDate.formatted(.dateTime.day()))
                    .font(.cabin(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
            }
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(bill.title)
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text("Recurring")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(bill.amount, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }
}

private struct TimelineCreditRow: View {
    let obligation: UpcomingCreditObligation
    let currencyCode: String
    let currencyLocale: Locale

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(obligation.dueDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.cabin(size: 12, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.yellow)
                Text(obligation.dueDate.formatted(.dateTime.day()))
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.ink)
            }
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(obligation.title)
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("Credit / PayLater")
                        .foregroundStyle(Palette.muted)
                    if obligation.isOverdue {
                        Text("· Overdue")
                            .foregroundStyle(Palette.coral)
                    } else if obligation.summary.isStatementClosed {
                        Text("· Statement due")
                            .foregroundStyle(Palette.yellow)
                    }
                }
                .font(.cabin(size: 12, weight: .medium))
                .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(obligation.amount, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }
}

#Preview {
    BillsView().padding().background(Palette.paper)
}
