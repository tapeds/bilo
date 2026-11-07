import SwiftUI
import SwiftData

private enum ActivityKind: Equatable {
    case expense
    case income
    case transfer
}

private struct ActivityEntry: Identifiable {
    let id = UUID()
    let title: String
    let category: String
    let account: String
    let date: Date
    let amount: Double
    let currencyCode: String
    let kind: ActivityKind
    let symbol: String
    let tint: Color
}

private struct ActivityDayGroup: Identifiable {
    let date: Date
    let entries: [ActivityEntry]
    var id: Date { date }
}

struct ActivityView: View {
    @State private var cycleDate = Date.now
    @State private var showingDatePicker = false
    @State private var selectedCycleYear = Calendar.current.component(.year, from: .now)
    @State private var selectedCycleMonth = Calendar.current.component(.month, from: .now)
    @State private var categoryFilter = "All categories"
    @State private var accountFilter = "All accounts"
    @Query private var preferences: [FinancePreferences]
    @Query private var savedTransactions: [FinanceTransaction]
    @Query private var savedCategories: [FinanceCategory]
    private var monthStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }

    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: cycleDate, startDay: monthStartDay)
    }

    private var entries: [ActivityEntry] {
        savedTransactions.map { transaction in
            let kind: ActivityKind = switch transaction.type {
            case "Income": .income
            case "Transfer": .transfer
            default: .expense
            }
            let category = savedCategories.first { $0.name == transaction.categoryName }
            return ActivityEntry(
                title: transaction.title,
                category: transaction.categoryName,
                account: transaction.accountName,
                date: transaction.date,
                amount: transaction.amount,
                currencyCode: currencyCode,
                kind: kind,
                symbol: category?.icon ?? "tag.fill",
                tint: CategoryStyle.color(named: category?.colorName, categoryName: transaction.categoryName)
            )
        }
    }

    private var filteredEntries: [ActivityEntry] {
        entries.filter { entry in
            FinanceMonthCycle.contains(entry.date, cycleStarting: cycleStart, startDay: monthStartDay)
                && (categoryFilter == "All categories" || entry.category == categoryFilter)
                && (accountFilter == "All accounts" || entry.account == accountFilter)
        }.sorted { $0.date > $1.date }
    }

    private var spent: Double { filteredEntries.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount } }
    private var received: Double { filteredEntries.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount } }
    private var groupedEntries: [ActivityDayGroup] {
        let groups = Dictionary(grouping: filteredEntries) { Calendar.current.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { ActivityDayGroup(date: $0, entries: groups[$0] ?? []) }
    }
    private var categories: [String] { ["All categories"] + Array(Set(entries.map(\.category))).sorted() }
    private var accounts: [String] { ["All accounts"] + Array(Set(entries.map(\.account))).sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            monthSelector
            totalsCard
            filterBar
            if groupedEntries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 26, weight: .medium)).foregroundStyle(Palette.muted)
                    Text("No activity yet").font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 170).padding(20)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 19) {
                    ForEach(groupedEntries) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(group.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.muted)
                                Spacer()
                                let dailyExpenses = group.entries.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }
                                Text("− \(dailyExpenses, format: .currency(code: currencyCode).precision(.fractionLength(0)))")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.ink)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Palette.line, in: Capsule())
                            }
                            .padding(.bottom, 5)
                            ForEach(group.entries) { entry in ActivityEntryRow(entry: entry) }
                        }
                    }
                }
            }
        }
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
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Palette.card, in: Capsule())
                    }
                    .accessibilityIdentifier("activity.yearFilter")

                    Picker("Activity month cycle", selection: $selectedCycleMonth) {
                        ForEach(1...12, id: \.self) { month in
                            let date = cycleStart(year: selectedCycleYear, month: month)
                            Text(FinanceMonthCycle.title(for: date, startDay: monthStartDay))
                                .tag(month)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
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
                            cycleDate = cycleStart(year: selectedCycleYear, month: selectedCycleMonth)
                            showingDatePicker = false
                        }
                    }
                }
            }
            .presentationDetents([.height(300)])
            .presentationDragIndicator(.visible)
        }
    }

    private var monthSelector: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 38, height: 38)
                    .background(Palette.line, in: Circle())
            }
            .frame(height: 38)
            .accessibilityLabel("Previous activity cycle")

            Spacer(minLength: 8)

            Button {
                selectedCycleYear = Calendar.current.component(.year, from: .now)
                selectedCycleMonth = Calendar.current.component(.month, from: .now)
                showingDatePicker = true
            } label: {
                Text(compactCycleTitle)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 38)
                    .background(Palette.card, in: Capsule())
            }
            .frame(height: 38)
            .accessibilityLabel("Choose activity month cycle. Current cycle: \(FinanceMonthCycle.title(for: cycleStart, startDay: monthStartDay, includeYear: true))")
            .accessibilityIdentifier("activity.datePicker")

            Spacer(minLength: 8)

            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 38, height: 38)
                    .background(Palette.line, in: Circle())
            }
            .frame(height: 38)
            .accessibilityLabel("Next activity cycle")
        }
        .padding(.horizontal, 2)
    }

    private var compactCycleTitle: String {
        let end = FinanceMonthCycle.end(after: cycleStart, startDay: monthStartDay)
        let startDate = cycleStart.formatted(.dateTime.month(.abbreviated).day())
        let endDate = end.formatted(.dateTime.month(.abbreviated).day())
        let startYear = Calendar.current.component(.year, from: cycleStart)
        let endYear = Calendar.current.component(.year, from: end)
        if startYear == endYear {
            return "\(startDate) – \(endDate) \(String(endYear))"
        }
        return "\(startDate) \(String(startYear)) – \(endDate) \(String(endYear))"
    }

    private var totalsCard: some View {
        HStack(spacing: 0) {
            ActivityTotal(title: "Spent", amount: spent, symbol: "arrow.up.right", color: Palette.coral, currencyCode: currencyCode)
            Rectangle().fill(Palette.line).frame(width: 1, height: 37).padding(.horizontal, 14)
            ActivityTotal(title: "Received", amount: received, symbol: "arrow.down.left", color: Palette.lime, currencyCode: currencyCode)
        }
        .padding(17)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var filterBar: some View {
        HStack(spacing: 9) {
            filterMenu(title: categoryFilter, options: categories) { categoryFilter = $0 }
            filterMenu(title: accountFilter, options: accounts) { accountFilter = $0 }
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
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 11).padding(.vertical, 10)
            .background(Palette.card, in: Capsule())
        }
        .accessibilityIdentifier(title == "All categories" || categories.contains(title) ? "activity.categoryFilter" : "activity.accountFilter")
    }

    private func shiftMonth(_ offset: Int) {
        cycleDate = Calendar.current.date(byAdding: .month, value: offset, to: cycleStart) ?? cycleDate
    }

    private func cycleStart(year: Int, month: Int) -> Date {
        var calendar = Calendar.current
        calendar.timeZone = .current
        let monthComponents = DateComponents(year: year, month: month, day: 1)
        guard let monthDate = calendar.date(from: monthComponents) else { return cycleDate }
        let dayRange = calendar.range(of: .day, in: .month, for: monthDate)
        var startComponents = monthComponents
        startComponents.day = min(monthStartDay, dayRange?.count ?? 28)
        return calendar.date(from: startComponents) ?? monthDate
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
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
                Text(amount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                    .font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ActivityEntryRow: View {
    let entry: ActivityEntry

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: entry.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(entry.tint)
                .frame(width: 39, height: 39).background(entry.tint.opacity(0.20), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                Text("\(entry.category) · \(entry.account)").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 5)
            Text("\(entry.kind == .income ? "+" : entry.kind == .transfer ? "↔" : "−") \(entry.amount, format: .currency(code: entry.currencyCode).precision(.fractionLength(0)))")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(12)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }
}

#Preview {
    ActivityView().padding().background(Palette.paper)
}
