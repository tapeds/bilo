import SwiftUI
import SwiftData

struct BillsView: View {
    let snapshot: WorkspaceSnapshot
    let upcomingWindowDays: Int

    @State private var displayedCycleDate = Date.now
    @State private var selectedDate: Date?
    @State private var editingBill: FinanceBill?
    @State private var selectedCreditAccount: FinanceAccount?

    private var currencyLocale: Locale { MoneyFormatter.locale(for: snapshot.currencyCode) }

    private var mondayCalendar: Calendar {
        var calendar = snapshot.calendar
        calendar.firstWeekday = 2
        return calendar
    }

    var body: some View {
        let projection = snapshot.billsCalendar(
            for: displayedCycleDate,
            windowDays: upcomingWindowDays,
            selectedDate: selectedDate
        )
        VStack(alignment: .leading, spacing: 20) {
            calendarCard(projection: projection)
            nextDueSummary(projection: projection)
            timeline(projection: projection)
        }
        .sheet(item: $editingBill) { bill in
            BillEditorSheet(bill: bill)
        }
        .sheet(item: $selectedCreditAccount) { account in
            CreditAccountDetailSheet(account: account)
        }
    }

    private func calendarCard(projection: BillsCalendarProjection) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(projection.cycleTitle)
                    .font(.cabin(size: 22, weight: .semibold)).foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloSelection, value: projection.cycleStart)
                Spacer()
                Button { shiftCalendarMonth(-1, from: projection.cycleMonth) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .biloCard(cornerRadius: 22, strokeOpacity: 0.18)
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Previous bills month")
                Button { shiftCalendarMonth(1, from: projection.cycleMonth) } label: {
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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                    Text(day.capitalized).font(.cabin(size: 12, weight: .bold)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
                }
                ForEach(Array(projection.calendarDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        calendarDay(date, billCount: projection.billCountsByDay[snapshot.calendar.startOfDay(for: date)] ?? 0)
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
        let isSelected = selectedDate.map { snapshot.calendar.isDate(date, inSameDayAs: $0) } ?? false
        let isToday = snapshot.calendar.isDateInToday(date)
        let hasBill = billCount > 0
        let ringColor: Color = isSelected ? Palette.system : (isToday ? Palette.accent : .clear)
        return Button {
            withAnimation(.biloSelection) {
                if selectedDate.map({ snapshot.calendar.isDate(date, inSameDayAs: $0) }) == true {
                    selectedDate = nil
                } else {
                    selectedDate = snapshot.calendar.startOfDay(for: date)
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

    private func nextDueSummary(projection: BillsCalendarProjection) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Next \(projection.windowDays) days").font(.cabin(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                Text("\(projection.totalUpcomingCount) \(projection.totalUpcomingCount == 1 ? "payment" : "payments") due")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
            }
            Spacer()
            Text(projection.totalUpcomingAmount, format: .currency(code: snapshot.currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.8)
                .contentTransition(.numericText())
                .animation(.biloData, value: projection.totalUpcomingAmount)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .biloCard(cornerRadius: 18)
    }

    private func timeline(projection: BillsCalendarProjection) -> some View {
        let isEmpty = projection.visibleBills.isEmpty && projection.visibleCredit.isEmpty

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
                        ForEach(projection.visibleCredit) { obligation in
                            Button {
                                selectedCreditAccount = obligation.account
                            } label: {
                                TimelineCreditRow(
                                    obligation: obligation,
                                    currencyCode: snapshot.currencyCode,
                                    currencyLocale: currencyLocale
                                )
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                        ForEach(projection.visibleBills) { bill in
                            Button {
                                editingBill = bill
                            } label: {
                                TimelineBillRow(
                                    bill: bill,
                                    currencyCode: snapshot.currencyCode,
                                    currencyLocale: currencyLocale,
                                    symbol: projection.symbolFor(category: bill.categoryName)
                                )
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                    }
                }
            }
            .animation(.biloData, value: projection.visibleBills.map(\.persistentModelID))
            .animation(.biloData, value: projection.visibleCredit.map(\.id))
            .animation(.biloSelection, value: selectedDate)
        }
    }

    private func shiftCalendarMonth(_ offset: Int, from current: CycleMonth) {
        withAnimation(.biloSelection) {
            let target = current.offset(by: offset)
            displayedCycleDate = FinanceMonthCycle.startDate(for: target, rule: snapshot.cycleRule, calendar: mondayCalendar)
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
    BillsView(
        snapshot: WorkspaceSnapshot.build(workspace: nil, preferences: nil),
        upcomingWindowDays: UpcomingBillsWindow.defaultDays
    )
    .padding()
    .background(Palette.paper)
}
