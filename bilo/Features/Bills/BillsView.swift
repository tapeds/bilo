import SwiftUI
import SwiftData

private struct ScheduledBill: Identifiable {
    let id = UUID()
    let title: String
    let category: String
    let account: String
    let amount: Int
    let dueDate: Date
    let symbol: String
    let tint: Color
}

struct BillsView: View {
    @State private var displayedCycleDate = Date.now
    @State private var selectedDate: Date?
    @Query private var preferences: [FinancePreferences]
    private var monthStartDay: Int { preferences.first?.cycleStartDay ?? 1 }

    private var mondayCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }

    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: displayedCycleDate, startDay: monthStartDay, calendar: mondayCalendar)
    }

    private var bills: [ScheduledBill] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func dueDate(in days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: today) ?? today
        }

        return [
            ScheduledBill(title: "Internet", category: "Utilities", account: "", amount: 350_000, dueDate: dueDate(in: 3), symbol: "wifi", tint: Palette.system),
            ScheduledBill(title: "Streaming", category: "Subscriptions", account: "", amount: 159_000, dueDate: dueDate(in: 10), symbol: "play.rectangle", tint: Palette.system),
            ScheduledBill(title: "Electricity", category: "Utilities", account: "", amount: 725_000, dueDate: dueDate(in: 18), symbol: "bolt", tint: Palette.system)
        ]
    }

    private var next30Days: [ScheduledBill] {
        let start = Calendar.current.startOfDay(for: .now)
        let end = Calendar.current.date(byAdding: .day, value: 30, to: start) ?? start
        return bills.filter { $0.dueDate >= start && $0.dueDate < end }.sorted { $0.dueDate < $1.dueDate }
    }

    private var selectedDayBills: [ScheduledBill] {
        guard let selectedDate else { return [] }
        return next30Days.filter { Calendar.current.isDate($0.dueDate, inSameDayAs: selectedDate) }
    }

    private var calendarDays: [Date?] {
        let calendar = mondayCalendar
        guard let nextCycle = calendar.date(byAdding: .month, value: 1, to: cycleStart) else { return [] }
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
        VStack(alignment: .leading, spacing: 20) {
            calendarCard
            nextDueSummary
            timeline
        }
    }

    private var calendarCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(FinanceMonthCycle.title(for: cycleStart, startDay: monthStartDay, calendar: mondayCalendar))
                    .font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
                Spacer()
                Button { shiftCalendarMonth(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .background(Palette.paper, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous bills month")
                Button { shiftCalendarMonth(1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .background(Palette.paper, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next bills month")
            }
            .padding(.horizontal, 2)

            let allWeekdays = Calendar.current.veryShortStandaloneWeekdaySymbols
            let weekdays = Array(allWeekdays.dropFirst()) + [allWeekdays[0]]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, day in
                    Text(day.capitalized).font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
                }
                ForEach(Array(calendarDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        calendarDay(date)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        .padding(14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func calendarDay(_ date: Date) -> some View {
        let isSelected = selectedDate.map { Calendar.current.isDate(date, inSameDayAs: $0) } ?? false
        let isToday = Calendar.current.isDateInToday(date)
        let billCount = bills.filter { Calendar.current.isDate($0.dueDate, inSameDayAs: date) }.count
        let hasBill = billCount > 0
        let ringColor: Color = isSelected || isToday ? Palette.accent : .clear
        return Button { selectedDate = Calendar.current.startOfDay(for: date) } label: {
            Text(date.formatted(.dateTime.day()))
                .font(.system(size: 16, weight: isSelected || hasBill ? .semibold : .regular))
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
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (hasBill ? (billCount == 1 ? ", 1 bill due" : ", \(billCount) bills due") : ""))
    }

    private var nextDueSummary: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Next 30 days").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                Text("\(next30Days.count) bills due").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Text(next30Days.reduce(0) { $0 + $1.amount }, format: .currency(code: "IDR").precision(.fractionLength(0)))
                .font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Coming up").font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
                Spacer()
            }
            if let selectedDate {
                Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            let visibleBills = selectedDate == nil ? next30Days : selectedDayBills
            Group {
                if visibleBills.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "calendar").font(.system(size: 25, weight: .medium)).foregroundStyle(Palette.muted)
                        Text(selectedDate == nil ? "No bills coming up" : "No bills on this day")
                            .font(.system(size: 20, weight: .semibold)).foregroundStyle(Palette.ink)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 25).padding(.horizontal, 16)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    VStack(spacing: 10) {
                        ForEach(visibleBills) { bill in
                            TimelineBillRow(bill: bill)
                        }
                    }
                }
            }
        }
    }

    private func shiftCalendarMonth(_ offset: Int) {
        displayedCycleDate = mondayCalendar.date(byAdding: .month, value: offset, to: cycleStart) ?? displayedCycleDate
    }
}

private struct TimelineBillRow: View {
    let bill: ScheduledBill

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(bill.dueDate.formatted(.dateTime.month(.abbreviated)))
                    .font(.system(size: 12, weight: .bold)).tracking(0.7).foregroundStyle(Palette.muted)
                Text(bill.dueDate.formatted(.dateTime.day()))
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
            }
            .frame(width: 36)
            Text(bill.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
            Spacer(minLength: 6)
            Text(bill.amount, format: .currency(code: "IDR").precision(.fractionLength(0)))
                .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

#Preview {
    BillsView().padding().background(Palette.paper)
}
