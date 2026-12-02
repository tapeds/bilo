import SwiftUI

enum OnboardingStep: Int, CaseIterable {
    case welcome
    case payday
    case currency
    case accounts
    case categories
}

struct OnboardingOverviewStage: View {
    let step: OnboardingStep
    @Binding var draft: OnboardingDraft
    let onToggleCategory: (UUID) -> Void
    let onEditCategoryBudget: (OnboardingCategoryDraft) -> Void
    let onAddCustomCategory: () -> Void
    let onAddAccount: () -> Void
    let onEditAccount: (OnboardingAccountDraft) -> Void

    private struct CameraPose {
        let offsetY: CGFloat
        let scale: CGFloat
    }

    private var camera: CameraPose {
        switch step {
        case .welcome:
            return CameraPose(offsetY: 205, scale: 0.88)
        case .payday:
            return CameraPose(offsetY: 225, scale: 1.06)
        case .currency:
            return CameraPose(offsetY: 115, scale: 1.12)
        case .accounts:
            return CameraPose(offsetY: -15, scale: 1.10)
        case .categories:
            return CameraPose(offsetY: -175, scale: 1.04)
        }
    }

    private var activeCurrency: String {
        draft.currencyCode
    }

    private var sampleAmounts: (daily: Int, monthly: Int) {
        OnboardingCoordinator.sampleAmounts(for: activeCurrency)
    }

    private var displayedMonthlyBudget: Int {
        draft.totalMonthlyBudget > 0 ? draft.totalMonthlyBudget : sampleAmounts.monthly
    }

    private var totalNetWorth: Int {
        draft.accounts.reduce(0) { sum, acc in
            sum + (acc.kind == "Credit" ? -abs(acc.balance) : acc.balance)
        }
    }

    private func sectionOpacity(focused: Bool) -> Double {
        if step == .welcome { return 1.0 }
        return focused ? 1.0 : 0.18
    }

    private func cardStrokeOpacity(focused: Bool) -> Double {
        if step == .welcome { return 0.08 }
        return focused ? 0.18 : 0.06
    }

    var body: some View {
        let progress = draft.cycleProgress()
        let endDate = Calendar.current.date(byAdding: .day, value: -1, to: progress.nextStart) ?? progress.nextStart
        let cycleWindowText = "\(progress.start.formatted(.dateTime.month(.abbreviated).day())) – \(endDate.formatted(.dateTime.month(.abbreviated).day()))"
        let dailyAllowance = FinanceMath.dailyAllowance(
            budget: draft.totalMonthlyBudget,
            baselineExpenses: 0,
            daysRemaining: progress.daysRemainingInclusive
        )
        let displayedDailySafe = draft.totalMonthlyBudget > 0 ? dailyAllowance : sampleAmounts.daily

        VStack(spacing: 12) {
            cycleHero(windowText: cycleWindowText, daysLeft: progress.daysRemainingInclusive)
                .opacity(sectionOpacity(focused: step == .payday))
                .allowsHitTesting(step == .payday)

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .opacity(step == .welcome ? 1.0 : 0.25)

            safeToSpendStrip(displayedDailySafe: displayedDailySafe)
                .opacity(sectionOpacity(focused: step == .currency))
                .allowsHitTesting(step == .currency)

            summaryGroup

            categoriesCard(dailyAllowance: dailyAllowance)
                .opacity(sectionOpacity(focused: step == .categories))
                .allowsHitTesting(step == .categories)

            Spacer(minLength: 0)
        }
        .frame(width: 316, alignment: .top)
        .scaleEffect(camera.scale, anchor: .top)
        .offset(y: camera.offsetY)
    }

    private func cycleHero(windowText: String, daysLeft: Int) -> some View {
        let focused = step == .payday
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(windowText)
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Text("\(daysLeft) days left")
                    .font(.cabin(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.green)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Left in budget")
                    .font(.cabin(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.green)
                HStack(alignment: .firstTextBaseline) {
                    Text(MoneyFormatter.formatCompactCurrency(displayedMonthlyBudget, code: activeCurrency))
                        .font(.cabin(size: 30, weight: .bold))
                        .monospacedDigit()
                        .tracking(-0.7)
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                    Spacer()
                    Text("Spent \(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))")
                        .font(.cabin(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.muted)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line.opacity(0.55))
                    Capsule()
                        .fill(Palette.green)
                        .frame(width: geo.size.width * 0.24)
                }
            }
            .frame(height: 5)

            if focused {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Resets on")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text("of every month")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    Spacer()

                    OnboardingWheelPicker(
                        items: Array(1...31),
                        selection: $draft.cycleStartDay,
                        rowHeight: 28,
                        visibleHeight: 84
                    ) { day, isSelected in
                        Text("Day \(day)")
                            .font(.cabin(size: isSelected ? 15 : 12, weight: isSelected ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Palette.green : Palette.muted.opacity(0.38))
                    }
                    .frame(width: 96)
                }
                .padding(.top, 4)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    private func safeToSpendStrip(displayedDailySafe: Int) -> some View {
        let focused = step == .currency
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Safe to spend today")
                    .font(.cabin(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if focused {
                    Text(OnboardingCoordinator.currencyName(for: activeCurrency))
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.green)
                        .lineLimit(1)
                        .transition(.opacity)
                } else {
                    Text("On pace")
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.green)
                }
            }

            if focused {
                HStack(spacing: 8) {
                    OnboardingWheelPicker(
                        items: WorkspaceManager.availableCurrencies,
                        selection: $draft.currencyCode,
                        rowHeight: 26,
                        visibleHeight: 78
                    ) { code, isSelected in
                        Text(MoneyFormatter.currencySymbol(for: code))
                            .font(.cabin(size: isSelected ? 17 : 12, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Palette.green : Palette.muted.opacity(0.38))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(width: 54)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(MoneyFormatter.formatCompactNumber(displayedDailySafe))
                            .font(.cabin(size: 24, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .contentTransition(.numericText())
                        Text("/ day")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    Spacer(minLength: 4)

                    Text(activeCurrency)
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .transition(.opacity)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(MoneyFormatter.formatCompactCurrency(displayedDailySafe, code: activeCurrency))
                        .font(.cabin(size: 22, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                    Text("/ day")
                        .font(.cabin(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .clipped()
        .biloCard(cornerRadius: 14, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var summaryGroup: some View {
        let accountsFocused = step == .accounts
        return VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Upcoming · 7d")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("No bills due soon")
                        .font(.cabin(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))
                    .font(.cabin(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .opacity(sectionOpacity(focused: false))

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .padding(.leading, 14)
                .opacity(step == .welcome ? 1.0 : 0.25)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cash flow")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("This cycle")
                        .font(.cabin(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))
                    .font(.cabin(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .opacity(sectionOpacity(focused: false))

            Rectangle()
                .fill(Palette.hairline)
                .frame(height: 1)
                .padding(.leading, 14)
                .opacity(step == .welcome ? 1.0 : 0.25)

            netWorthSection(focused: accountsFocused)
                .opacity(sectionOpacity(focused: accountsFocused))
                .allowsHitTesting(accountsFocused)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .biloCard(cornerRadius: 14, strokeOpacity: cardStrokeOpacity(focused: accountsFocused))
    }

    private func netWorthSection(focused: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Net worth")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    if draft.accounts.isEmpty {
                        Text("No accounts yet")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    } else {
                        Text("\(draft.accounts.count) account\(draft.accounts.count == 1 ? "" : "s")")
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.green)
                    }
                }

                Spacer()

                Text(MoneyFormatter.formatCompactCurrency(totalNetWorth, code: activeCurrency))
                    .font(.cabin(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(totalNetWorth < 0 ? Palette.coral : Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())

                if focused {
                    Button {
                        onAddAccount()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.paper)
                            .frame(width: 28, height: 28)
                            .background(Palette.ink, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.biloSpring(scale: 0.90))
                    .accessibilityLabel("Add account")
                    .transition(.opacity)
                }
            }

            if focused && !draft.accounts.isEmpty {
                Rectangle()
                    .fill(Palette.hairline)
                    .frame(height: 1)

                if draft.accounts.count <= 3 {
                    accountRowsList
                        .transition(.opacity)
                } else {
                    ScrollView(showsIndicators: false) {
                        accountRowsList
                            .padding(.bottom, 10)
                    }
                    .frame(height: 96)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.06),
                                .init(color: .black, location: 0.80),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accountRowsList: some View {
        VStack(spacing: 0) {
            ForEach(Array(draft.accounts.enumerated()), id: \.element.id) { index, acc in
                Button {
                    onEditAccount(acc)
                } label: {
                    HStack(spacing: 8) {
                        Text(acc.name)
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(MoneyFormatter.formatCompactCurrency(acc.balance, code: activeCurrency))
                            .font(.cabin(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(acc.kind == "Credit" && acc.balance > 0 ? Palette.coral : Palette.muted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < draft.accounts.count - 1 {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 1)
                }
            }
        }
    }

    private func categoriesCard(dailyAllowance: Int) -> some View {
        let focused = step == .categories
        let totalMonthly = draft.totalMonthlyBudget

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Categories")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                if totalMonthly > 0 {
                    Text("\(MoneyFormatter.formatCompactCurrency(dailyAllowance, code: activeCurrency)) / day")
                        .font(.cabin(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.green)
                        .contentTransition(.numericText())
                } else {
                    Text("\(draft.selectedCategories.count) selected")
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
            }

            if focused {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(draft.categories) { cat in
                            let color = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
                            HStack(spacing: 10) {
                                Button {
                                    onToggleCategory(cat.id)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: cat.isSelected ? cat.icon : "plus")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(color)
                                            .frame(width: 22)

                                        Text(cat.name)
                                            .font(.cabin(size: 15, weight: .medium))
                                            .foregroundStyle(Palette.ink)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                if cat.isSelected {
                                    Button {
                                        onEditCategoryBudget(cat)
                                    } label: {
                                        Text(cat.budget > 0 ? MoneyFormatter.formatCompactCurrency(cat.budget, code: activeCurrency) : "Set")
                                            .font(.cabin(size: 13, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(cat.budget > 0 ? Palette.ink : Palette.muted)
                                            .padding(.vertical, 8)
                                            .padding(.leading, 14)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .opacity(cat.isSelected ? 1.0 : 0.40)
                            .padding(.vertical, 9)

                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 1)
                        }

                        Button {
                            onAddCustomCategory()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                                    .frame(width: 22)
                                Text("Add custom")
                                    .font(.cabin(size: 14, weight: .medium))
                                Spacer()
                            }
                            .foregroundStyle(Palette.muted)
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 16)
                }
                .frame(maxHeight: 330)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.03),
                            .init(color: .black, location: 0.88),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .transition(.opacity)
            } else {
                VStack(spacing: 7) {
                    ForEach(draft.selectedCategories.prefix(3)) { cat in
                        let color = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
                        HStack(spacing: 8) {
                            Image(systemName: cat.icon)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(color)
                                .frame(width: 16)
                            Text(cat.name)
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.ink.opacity(0.9))
                            Spacer()
                            Text(cat.budget > 0 ? MoneyFormatter.formatCompactCurrency(cat.budget, code: activeCurrency) : "—")
                                .font(.cabin(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.muted)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .clipped()
        .biloCard(cornerRadius: 14, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
