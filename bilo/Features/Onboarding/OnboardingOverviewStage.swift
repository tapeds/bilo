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
        let offsetX: CGFloat
        let offsetY: CGFloat
        let scale: CGFloat
    }

    private var camera: CameraPose {
        switch step {
        case .welcome:
            return CameraPose(offsetX: 0, offsetY: 225, scale: 0.88)
        case .payday:
            return CameraPose(offsetX: 0, offsetY: 225, scale: 1.12)
        case .currency:
            return CameraPose(offsetX: 82, offsetY: 145, scale: 1.36)
        case .accounts:
            return CameraPose(offsetX: -82, offsetY: 50, scale: 1.36)
        case .categories:
            return CameraPose(offsetX: 0, offsetY: -120, scale: 1.06)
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

    private func cardOpacity(focused: Bool) -> Double {
        if step == .welcome { return 1.0 }
        return focused ? 1.0 : 0.20
    }

    private func cardStrokeOpacity(focused: Bool) -> Double {
        if step == .welcome { return 0.16 }
        return focused ? 0.34 : 0.08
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

        VStack(spacing: 10) {
            cycleCard(windowText: cycleWindowText, daysLeft: progress.daysRemainingInclusive)
                .opacity(cardOpacity(focused: step == .payday))
                .allowsHitTesting(step == .payday)

            HStack(spacing: 10) {
                safeToSpendCard(displayedDailySafe: displayedDailySafe)
                    .opacity(cardOpacity(focused: step == .currency))
                    .allowsHitTesting(step == .currency)

                upcomingBillsCard
                    .opacity(cardOpacity(focused: false))
                    .allowsHitTesting(false)
            }
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                cashFlowCard
                    .opacity(cardOpacity(focused: false))
                    .allowsHitTesting(false)

                netWorthCard
                    .opacity(cardOpacity(focused: step == .accounts))
                    .allowsHitTesting(step == .accounts)
            }
            .fixedSize(horizontal: false, vertical: true)

            categoriesCard(dailyAllowance: dailyAllowance)
                .opacity(cardOpacity(focused: step == .categories))
                .allowsHitTesting(step == .categories)

            Spacer(minLength: 0)
        }
        .frame(width: 316, alignment: .top)
        .scaleEffect(camera.scale, anchor: .top)
        .offset(x: camera.offsetX, y: camera.offsetY)
    }

    private func cycleCard(windowText: String, daysLeft: Int) -> some View {
        let focused = step == .payday
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(windowText)
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("\(daysLeft) days left")
                    .font(.cabin(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.green)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))
                    .font(.cabin(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                Spacer()
                Text("of \(MoneyFormatter.formatCompactCurrency(displayedMonthlyBudget, code: activeCurrency))")
                    .font(.cabin(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
                    .contentTransition(.numericText())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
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
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Text("of every month")
                            .font(.cabin(size: 11, weight: .medium))
                            .foregroundStyle(Palette.muted.opacity(0.65))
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
                .padding(.top, 2)
                .transition(.opacity)
            }
        }
        .padding(14)
        .clipped()
        .biloCard(cornerRadius: 18, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func safeToSpendCard(displayedDailySafe: Int) -> some View {
        let focused = step == .currency
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Safe to spend")
                    .font(.cabin(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                if focused {
                    Spacer()
                    Text(activeCurrency)
                        .font(.cabin(size: 10, weight: .bold))
                        .foregroundStyle(Palette.green)
                        .transition(.opacity)
                }
            }

            if focused {
                HStack(spacing: 6) {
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
                    .frame(width: 52)

                    Text(MoneyFormatter.formatCompactNumber(displayedDailySafe))
                        .font(.cabin(size: 21, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                }
                .transition(.opacity)

                Text(OnboardingCoordinator.currencyName(for: activeCurrency))
                    .font(.cabin(size: 10, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .transition(.opacity)
            } else {
                Text(MoneyFormatter.formatCompactCurrency(displayedDailySafe, code: activeCurrency))
                    .font(.cabin(size: 21, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                Text("per day")
                    .font(.cabin(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.green)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(13)
        .clipped()
        .biloCard(cornerRadius: 16, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var upcomingBillsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Upcoming bills")
                .font(.cabin(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Text(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))
                .font(.cabin(size: 21, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
            Text("Next 7 days")
                .font(.cabin(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(13)
        .biloCard(cornerRadius: 16, strokeOpacity: 0.08)
        .drawingGroup()
    }

    private var cashFlowCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cash flow")
                .font(.cabin(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Text(MoneyFormatter.formatCompactCurrency(0, code: activeCurrency))
                .font(.cabin(size: 19, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
            Text("This cycle")
                .font(.cabin(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(13)
        .biloCard(cornerRadius: 16, strokeOpacity: 0.08)
        .drawingGroup()
    }

    private var netWorthCard: some View {
        let focused = step == .accounts
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Net worth")
                    .font(.cabin(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                if focused {
                    Spacer()
                    Button {
                        onAddAccount()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.green)
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.08), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.biloSpring(scale: 0.90))
                    .accessibilityLabel("Add account")
                    .transition(.opacity)
                }
            }

            Text(MoneyFormatter.formatCompactCurrency(totalNetWorth, code: activeCurrency))
                .font(.cabin(size: 19, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(totalNetWorth < 0 ? Palette.coral : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())

            if draft.accounts.isEmpty {
                Text("No accounts yet")
                    .font(.cabin(size: 11, weight: .medium))
                    .foregroundStyle(Palette.muted)
            } else {
                Text("\(draft.accounts.count) account\(draft.accounts.count == 1 ? "" : "s")")
                    .font(.cabin(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.green)
            }

            if focused && !draft.accounts.isEmpty {
                Divider().overlay(Color.white.opacity(0.08)).padding(.top, 2)
                if draft.accounts.count <= 3 {
                    accountRowsList
                        .transition(.opacity)
                } else {
                    ScrollView(showsIndicators: false) {
                        accountRowsList
                            .padding(.bottom, 12)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(13)
        .clipped()
        .biloCard(cornerRadius: 16, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var accountRowsList: some View {
        VStack(spacing: 0) {
            ForEach(Array(draft.accounts.enumerated()), id: \.element.id) { index, acc in
                Button {
                    onEditAccount(acc)
                } label: {
                    HStack(spacing: 6) {
                        Text(acc.name)
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.ink.opacity(0.92))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(MoneyFormatter.formatCompactCurrency(acc.balance, code: activeCurrency))
                            .font(.cabin(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(acc.kind == "Credit" && acc.balance > 0 ? Palette.coral : Palette.muted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < draft.accounts.count - 1 {
                    Divider().overlay(Color.white.opacity(0.05))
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
                            HStack(spacing: 11) {
                                Button {
                                    onToggleCategory(cat.id)
                                } label: {
                                    HStack(spacing: 11) {
                                        Image(systemName: cat.isSelected ? cat.icon : "plus")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(color)
                                            .frame(width: 32, height: 32)
                                            .background(color.opacity(0.18), in: Circle())

                                        Text(cat.name)
                                            .font(.cabin(size: 15, weight: .semibold))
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
                                            .font(.cabin(size: 14, weight: .semibold))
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

                            Divider().overlay(Color.white.opacity(0.06))
                        }

                        Button {
                            onAddCustomCategory()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Add custom")
                                    .font(.cabin(size: 14, weight: .semibold))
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
                VStack(spacing: 6) {
                    ForEach(draft.selectedCategories.prefix(3)) { cat in
                        let color = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
                        HStack(spacing: 8) {
                            Circle()
                                .fill(color)
                                .frame(width: 7, height: 7)
                            Text(cat.name)
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.ink.opacity(0.88))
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
        .padding(14)
        .clipped()
        .biloCard(cornerRadius: 16, strokeOpacity: cardStrokeOpacity(focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
