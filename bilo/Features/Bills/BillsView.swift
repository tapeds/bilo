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
        VStack(alignment: .leading, spacing: 18) {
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
            HStack(spacing: 8) {
                Text(projection.cycleTitle)
                    .font(.cabin(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                    .animation(.biloSelection, value: projection.cycleStart)
                Spacer()
                Button { shiftCalendarMonth(-1, from: projection.cycleMonth) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .background(Palette.paper, in: Circle())
                        .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Previous bills month")
                Button { shiftCalendarMonth(1, from: projection.cycleMonth) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .background(Palette.paper, in: Circle())
                        .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 1))
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Next bills month")
            }
            .padding(.horizontal, 2)

            let allWeekdays = Calendar.current.veryShortStandaloneWeekdaySymbols
            let weekdays = Array(allWeekdays.dropFirst()) + [allWeekdays[0]]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                    Text(day.capitalized)
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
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
        .biloCard(cornerRadius: 14)
    }

    private func calendarDay(_ date: Date, billCount: Int) -> some View {
        let isSelected = selectedDate.map { snapshot.calendar.isDate(date, inSameDayAs: $0) } ?? false
        let isToday = snapshot.calendar.isDateInToday(date)
        let hasBill = billCount > 0
        let ringColor: Color = isSelected ? Palette.ink : (isToday ? Palette.accent : .clear)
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
                .font(.cabin(size: 15, weight: isSelected || hasBill ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Palette.paper : Palette.ink)
                .frame(width: 34, height: 34)
                .background {
                    Circle().fill(
                        isSelected ? Palette.ink :
                            hasBill ? Palette.accent.opacity(0.22) : Color.clear
                    )
                }
                .overlay {
                    Circle().stroke(ringColor, lineWidth: isSelected ? 1.5 : 1)
                }
                .animation(.biloSelection, value: isSelected)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.biloSpring(scale: 0.90))
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (hasBill ? (billCount == 1 ? ", 1 bill due" : ", \(billCount) bills due") : ""))
    }

    private func nextDueSummary(projection: BillsCalendarProjection) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next \(projection.windowDays) days")
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("\(projection.totalUpcomingCount) \(projection.totalUpcomingCount == 1 ? "payment" : "payments") due")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .contentTransition(.numericText())
                }
                Spacer()
                Text(projection.totalUpcomingAmount, format: .currency(code: snapshot.currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                    .font(.cabin(size: 18, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
                    .animation(.biloData, value: projection.totalUpcomingAmount)
            }
            .padding(.horizontal, 4)

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
        }
    }

    private func timeline(projection: BillsCalendarProjection) -> some View {
        let isEmpty = projection.visibleBills.isEmpty && projection.visibleCredit.isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Coming up")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if let selectedDate {
                    Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 4)

            Group {
                if isEmpty {
                    EmptyStateCard(
                        icon: "calendar",
                        message: selectedDate == nil ? "No bills coming up" : "No bills on this day"
                    )
                    .transition(.opacity)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(projection.visibleCredit.enumerated()), id: \.element.id) { index, obligation in
                            if index > 0 {
                                rowDivider
                            }
                            Button {
                                selectedCreditAccount = obligation.account
                            } label: {
                                TimelineCreditRow(
                                    obligation: obligation,
                                    currencyCode: snapshot.currencyCode,
                                    currencyLocale: currencyLocale
                                )
                            }
                            .buttonStyle(.biloRow)
                        }
                        ForEach(Array(projection.visibleBills.enumerated()), id: \.element.persistentModelID) { index, bill in
                            if index > 0 || !projection.visibleCredit.isEmpty {
                                rowDivider
                            }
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
                            .buttonStyle(.biloRow)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .biloCard(cornerRadius: 14)
                }
            }
            .animation(.biloData, value: projection.visibleBills.map(\.persistentModelID))
            .animation(.biloData, value: projection.visibleCredit.map(\.id))
            .animation(.biloSelection, value: selectedDate)
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .padding(.leading, 62)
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
            VStack(spacing: 1) {
                Text(bill.dueDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.cabin(size: 11, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(Palette.muted)
                Text(bill.dueDate.formatted(.dateTime.day()))
                    .font(.cabin(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
            }
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(bill.title)
                    .font(.cabin(size: 15, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text("Recurring")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(bill.amount, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                .font(.cabin(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

private struct TimelineCreditRow: View {
    let obligation: UpcomingCreditObligation
    let currencyCode: String
    let currencyLocale: Locale

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 1) {
                Text(obligation.dueDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.cabin(size: 11, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.yellow)
                Text(obligation.dueDate.formatted(.dateTime.day()))
                    .font(.cabin(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.ink)
            }
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(obligation.title)
                    .font(.cabin(size: 15, weight: .medium))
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
                .monospacedDigit()
                .foregroundStyle(obligation.isOverdue ? Palette.coral : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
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
