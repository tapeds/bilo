import SwiftUI
import SwiftData

/// Sheet for adjusting or resetting the start date of a single nominal monthly cycle.
struct AdjustCycleDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let workspace: FinanceWorkspace
    let cycleMonth: CycleMonth
    let fallbackStartDay: Int

    @State private var selectedDate: Date = .now

    private var rule: CycleRule {
        workspace.resolvedCycleRule(fallbackStartDay: fallbackStartDay)
    }

    private var defaultDate: Date {
        FinanceMonthCycle.defaultStartDate(for: cycleMonth, rule: rule)
    }

    private var currentStartDate: Date {
        FinanceMonthCycle.startDate(for: cycleMonth, rule: rule)
    }

    private var allowedRange: ClosedRange<Date> {
        FinanceMonthCycle.overrideBounds(for: cycleMonth, rule: rule)
    }

    private var isOverridden: Bool {
        rule.hasOverride(for: cycleMonth)
    }

    private var previewEndDate: Date {
        var previewRule = rule
        previewRule.overrides[cycleMonth.key] = CycleRule.dateKey(for: selectedDate)
        return FinanceMonthCycle.end(after: selectedDate, rule: previewRule)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(cycleMonth.displayTitle())
                            .font(.cabin(size: 18, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("Default start: \(defaultDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()))")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                        Text("Cycle will run \(selectedDate.formatted(.dateTime.month(.abbreviated).day())) – \(previewEndDate.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .biloCard(cornerRadius: 16)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pick payday / cycle start")
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        DatePicker(
                            "Cycle start date",
                            selection: $selectedDate,
                            in: allowedRange,
                            displayedComponents: [.date]
                        )
                        .datePickerStyle(.graphical)
                        .tint(Palette.accent)
                    }
                    .padding(14)
                    .biloCard(cornerRadius: 16)

                    if isOverridden {
                        Button(role: .destructive) {
                            resetOverride()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Reset to default", systemImage: "arrow.counterclockwise")
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.coral)
                                Spacer()
                            }
                            .padding(14)
                            .biloCard(cornerRadius: 16)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                        .accessibilityIdentifier("cycleOverride.resetButton")
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Adjust cycle start")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveOverride() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .accessibilityIdentifier("cycleOverride.saveButton")
                }
            }
            .onAppear {
                let clamped = min(max(currentStartDate, allowedRange.lowerBound), allowedRange.upperBound)
                selectedDate = clamped
            }
        }
        .presentationDetents([.large])
    }

    private func saveOverride() {
        let calendar = Calendar.current
        if calendar.isDate(selectedDate, inSameDayAs: defaultDate) {
            workspace.setCycleOverride(for: cycleMonth, date: nil, calendar: calendar)
        } else {
            workspace.setCycleOverride(for: cycleMonth, date: selectedDate, calendar: calendar)
        }
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private func resetOverride() {
        workspace.setCycleOverride(for: cycleMonth, date: nil)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}

/// Dedicated Settings sub-screen for configuring a workspace's monthly cycle schedule and per-month overrides.
struct MonthlyCycleSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]

    let workspace: FinanceWorkspace

    @State private var selectedYear: Int = Calendar.current.component(.year, from: .now)
    @State private var editingCycleMonth: CycleMonth?

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }

    private var rule: CycleRule {
        workspace.resolvedCycleRule(fallbackStartDay: fallbackStartDay)
    }

    private var currentCycleMonth: CycleMonth {
        FinanceMonthCycle.cycleMonth(containing: .now, rule: rule)
    }

    private var currentCycleTitle: String {
        let start = FinanceMonthCycle.startDate(for: currentCycleMonth, rule: rule)
        return FinanceMonthCycle.title(for: start, rule: rule)
    }

    private var monthsInSelectedYear: [CycleMonth] {
        (1...12).map { CycleMonth(year: selectedYear, month: $0) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Current cycle summary banner
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Current cycle · \(workspace.name)")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Text(currentCycleTitle)
                            .font(.cabin(size: 20, weight: .bold))
                            .foregroundStyle(Palette.ink)
                            .contentTransition(.numericText())
                    }
                    Spacer()
                    Image(systemName: "calendar")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 40, height: 40)
                        .background(Palette.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(14)
                .biloCard(cornerRadius: 16)

                // Schedule rule card
                VStack(alignment: .leading, spacing: 14) {
                    Text("Default schedule")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)

                    HStack {
                        Text("Month starts on")
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Picker("Month starts on", selection: Binding(get: { rule.startDay }, set: updateCycleDay)) {
                            ForEach(1...31, id: \.self) { day in Text("\(day)").tag(day) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.accent)
                    }

                    Divider().overlay(Palette.line)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("If on weekend")
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)

                        HStack(spacing: 6) {
                            ForEach(CycleWeekendRule.allCases, id: \.self) { option in
                                let isSelected = rule.weekendRule == option
                                Button {
                                    withAnimation(.biloSelection) {
                                        updateWeekendRule(option)
                                    }
                                } label: {
                                    Text(shortWeekendLabel(for: option))
                                        .font(.cabin(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                        .foregroundStyle(isSelected ? Palette.paper : Palette.muted)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            isSelected ? Palette.accent : Palette.paper,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.97))
                            }
                        }
                        .accessibilityIdentifier("settings.weekendRulePicker")
                    }
                }
                .padding(16)
                .biloCard(cornerRadius: 16)

                // Interactive yearly schedule — tap any cycle to override its start date
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cycle schedule")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            Text("Tap any cycle to set a custom start date")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted.opacity(0.85))
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            Button {
                                selectedYear -= 1
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                                    .frame(width: 28, height: 28)
                                    .background(Palette.paper, in: Circle())
                            }
                            .buttonStyle(.biloSpring(scale: 0.92))

                            Text(String(selectedYear))
                                .font(.cabin(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .frame(minWidth: 42)
                                .contentTransition(.numericText())

                            Button {
                                selectedYear += 1
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                                    .frame(width: 28, height: 28)
                                    .background(Palette.paper, in: Circle())
                            }
                            .buttonStyle(.biloSpring(scale: 0.92))
                        }
                    }

                    Divider().overlay(Palette.line)

                    ForEach(monthsInSelectedYear, id: \.self) { cm in
                        cycleRow(for: cm)
                        if cm != monthsInSelectedYear.last {
                            Divider().overlay(Palette.line.opacity(0.6))
                        }
                    }
                }
                .padding(14)
                .biloCard(cornerRadius: 16)
            }
            .padding(16)
        }
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("Monthly cycle")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingCycleMonth) { cm in
            AdjustCycleDateSheet(
                workspace: workspace,
                cycleMonth: cm,
                fallbackStartDay: fallbackStartDay
            )
        }
    }

    @ViewBuilder
    private func cycleRow(for cm: CycleMonth) -> some View {
        let start = FinanceMonthCycle.startDate(for: cm, rule: rule)
        let title = FinanceMonthCycle.title(for: start, rule: rule)
        let isCustom = rule.hasOverride(for: cm)
        let isCurrent = cm == currentCycleMonth
        let exactRule = CycleRule(startDay: rule.startDay, weekendRule: .none)
        let exactDate = FinanceMonthCycle.defaultStartDate(for: cm, rule: exactRule)
        let wasWeekendShifted = !isCustom && !Calendar.current.isDate(start, inSameDayAs: exactDate)

        HStack(spacing: 10) {
            Button {
                editingCycleMonth = cm
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.ink)

                        if isCurrent {
                            Text("· Now")
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }

                        if isCustom {
                            Text("· Custom")
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.accent)
                        }
                    }

                    if isCustom {
                        let defaultStart = FinanceMonthCycle.defaultStartDate(for: cm, rule: rule)
                        Text("Starts \(start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · default \(defaultStart.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.accent)
                    } else if wasWeekendShifted {
                        Text("Starts \(start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · shifted from \(exactDate.formatted(.dateTime.weekday(.abbreviated).day()))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    } else {
                        Text("Starts \(start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isCustom {
                Button {
                    workspace.setCycleOverride(for: cm, date: nil)
                    FinanceSyncCoordinator.saveAndSync(modelContext)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.coral)
                        .frame(width: 30, height: 30)
                        .background(Palette.coral.opacity(0.14), in: Circle())
                }
                .buttonStyle(.biloSpring(scale: 0.92))
                .accessibilityLabel("Reset \(cm.displayTitle()) to default")
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted.opacity(0.6))
            }
        }
        .padding(.vertical, 4)
    }

    private func updateCycleDay(_ day: Int) {
        workspace.cycleStartDay = day
        if workspace.isDefault {
            if let preference = preferences.first {
                preference.cycleStartDay = day
            } else {
                modelContext.insert(FinancePreferences(cycleStartDay: day))
            }
        }
        FinanceSyncCoordinator.saveAndSync(modelContext)
    }

    private func shortWeekendLabel(for option: CycleWeekendRule) -> String {
        switch option {
        case .none: return "Exact date"
        case .previousWeekday: return "Before (Fri)"
        case .nextWeekday: return "After (Mon)"
        }
    }

    private func updateWeekendRule(_ newRule: CycleWeekendRule) {
        workspace.cycleWeekendRule = newRule
        FinanceSyncCoordinator.saveAndSync(modelContext)
    }
}

extension CycleMonth: Identifiable {
    public var id: String { key }
}
