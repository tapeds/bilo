//
//  MainTabView.swift
//  bilo
//

import SwiftUI
import SwiftData

private struct AccountBalanceTarget: Identifiable {
    let account: FinanceAccount
    var id: PersistentIdentifier { account.persistentModelID }
}

struct MainTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var appState = AppState.shared
    @State private var selectedTab: AppTab = .overview
    @State private var showingAdd = false
    @State private var showingWorkspaceManager = false
    @State private var showingAddAccount = false
    @Query(sort: \FinanceWorkspace.createdAt) private var allWorkspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @AppStorage(UpcomingBillsWindow.storageKey) private var upcomingWindowDays: Int = UpcomingBillsWindow.defaultDays
    @State private var showingSettings = false
    @State private var showingBudgets = false
    @State private var showingSplits = false
    @State private var editingAccount: AccountBalanceTarget?
    @Query private var accounts: [FinanceAccount]
    @Query private var categories: [FinanceCategory]
    @Query private var transactions: [FinanceTransaction]
    @Query private var preferences: [FinancePreferences]
    @Query(sort: \FinanceBill.dueDate) private var bills: [FinanceBill]
    @Query private var budgetShifts: [BudgetShift]
    @Query(sort: \FinanceExpenseSplit.date, order: .reverse) private var expenseSplits: [FinanceExpenseSplit]

    private var sortedWorkspaces: [FinanceWorkspace] {
        allWorkspaces.sorted { a, b in
            if a.isDefault != b.isDefault {
                return a.isDefault && !b.isDefault
            }
            return a.createdAt < b.createdAt
        }
    }

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: allWorkspaces, activeIdString: activeWorkspaceIdString)
    }

    private var workspaceTransactions: [FinanceTransaction] {
        transactions.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var workspaceCategories: [FinanceCategory] {
        categories.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var workspaceAccounts: [FinanceAccount] {
        accounts.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var workspaceBills: [FinanceBill] {
        bills.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var workspaceSplits: [FinanceExpenseSplit] {
        expenseSplits.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    var body: some View {
        mainInterface
    }

    private var mainInterface: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    Group {
                        switch selectedTab {
                        case .overview:
                            overviewContent
                        case .activity:
                            ActivityView()
                        case .bills:
                            BillsView()
                        case .accounts:
                            accountsContent
                        }
                    }
                    .id(selectedTab)
                    .transition(.opacity.combined(with: .offset(y: 4)))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 94)
                .animation(.biloData, value: activeWorkspaceIdString)
            }
            bottomBar
        }
        .background(
            ZStack {
                Palette.paper.ignoresSafeArea()
                AmbientGlowView(
                    tab: selectedTab,
                    workspaceId: activeWorkspace?.id,
                    colorName: activeWorkspace?.colorName
                )
            }
        )
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingAdd, onDismiss: syncWidgetSnapshot) { AddTransactionSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingSettings, onDismiss: syncWidgetSnapshot) { SettingsSheet() }
        .sheet(isPresented: $showingBudgets, onDismiss: syncWidgetSnapshot) { BudgetsSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingSplits, onDismiss: syncWidgetSnapshot) { SplitsOverviewSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingWorkspaceManager, onDismiss: syncWidgetSnapshot) {
            ManageWorkspacesSheet()
        }
        .sheet(isPresented: $showingAddAccount, onDismiss: syncWidgetSnapshot) { AccountEditorSheet(workspaceId: activeWorkspace?.id) }
        .sheet(item: $editingAccount, onDismiss: syncWidgetSnapshot) { target in
            AccountEditorSheet(account: target.account, workspaceId: activeWorkspace?.id)
        }
        .onAppear {
            let def = WorkspaceManager.ensureDefaultWorkspace(in: modelContext)
            if activeWorkspaceIdString.isEmpty {
                activeWorkspaceIdString = def.id.uuidString
            }
            BillSyncService.syncDueBills(modelContext: modelContext)
            syncWidgetSnapshot()
            DraftExpenseStore.shared.reload()
            if appState.showingAddTransaction {
                showingAdd = true
                appState.showingAddTransaction = false
            }
        }
        .onOpenURL { url in
            if url.scheme == "bilo" {
                if url.host == "overview" {
                    selectedTab = .overview
                } else if url.host == "add" || url.host == "log-transaction" || url.host == "add-expense" {
                    showingAdd = true
                }
            }
        }
        .onChange(of: appState.showingAddTransaction) { _, newValue in
            if newValue {
                showingAdd = true
                appState.showingAddTransaction = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openAddTransactionSheet)) { _ in
            showingAdd = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            BillSyncService.syncDueBills(modelContext: modelContext)
            syncWidgetSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            BillSyncService.syncDueBills(modelContext: modelContext)
            syncWidgetSnapshot()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                BillSyncService.syncDueBills(modelContext: modelContext)
                DraftExpenseStore.shared.reload()
            }
            if newPhase == .active || newPhase == .background {
                syncWidgetSnapshot()
            }
        }
        .onChange(of: transactions) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: accounts) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: categories) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: bills) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: preferences) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: activeWorkspaceIdString) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: cycleRule) { _, _ in
            syncWidgetSnapshot()
        }
    }

    private func syncWidgetSnapshot() {
        TodayWidgetDataManager.shared.update(
            transactions: workspaceTransactions,
            categories: workspaceCategories,
            bills: workspaceBills,
            preferences: preferences.first,
            cycleRule: cycleRule,
            currencyOverride: currencyCode,
            workspaceColorName: activeWorkspace?.colorName,
            workspaceId: activeWorkspace?.id,
            shifts: budgetShifts
        )
    }

    private var header: some View {
        ZStack {
            Group {
                if selectedTab == .overview {
                    Menu {
                        ForEach(sortedWorkspaces) { ws in
                            Button {
                                withAnimation(.biloData) {
                                    activeWorkspaceIdString = ws.id.uuidString
                                }
                                syncWidgetSnapshot()
                            } label: {
                                if activeWorkspace?.id == ws.id {
                                    Label(ws.name, systemImage: "checkmark")
                                } else if ws.isDefault {
                                    Text(ws.name)
                                } else {
                                    Label(ws.name, systemImage: ws.icon)
                                }
                            }
                        }
                        Divider()
                        Button {
                            showingWorkspaceManager = true
                        } label: {
                            Label("Manage workspaces", systemImage: "slider.horizontal.3")
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if let ws = activeWorkspace, !ws.isDefault {
                                Image(systemName: ws.icon)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(CategoryStyle.color(named: ws.colorName))
                            }
                            Text(activeWorkspace?.name ?? "Default")
                                .font(.cabin(size: 24, weight: .bold))
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(Palette.ink)
                    }
                    .accessibilityIdentifier("workspacePicker")
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(selectedTab.rawValue)
                        .font(.cabin(size: 20, weight: .bold))
                        .foregroundStyle(Palette.ink)
                }
            }
            .frame(maxWidth: .infinity)

            HStack {
                Spacer()
                if selectedTab == .overview {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 42, height: 42)
                            .biloCard(cornerRadius: 21, strokeOpacity: 0.18)
                    }
                    .buttonStyle(.biloSpring(scale: 0.92))
                    .accessibilityLabel("Settings")
                } else if selectedTab == .accounts {
                    Button { showingAddAccount = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 42, height: 42)
                            .biloCard(cornerRadius: 21, strokeOpacity: 0.18)
                    }
                    .buttonStyle(.biloSpring(scale: 0.92))
                    .accessibilityLabel("Add account")
                    .accessibilityIdentifier("accounts.addButton")
                }
            }
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 24) {
            Button {
                showingBudgets = true
            } label: {
                BudgetCycleCard()
            }
            .buttonStyle(.biloSpring(scale: 0.99))

            DraftExpenseReviewDropdown()

            overviewSummaryGrid
        }
    }

    private var overviewSummaryGrid: some View {
        let wsTxs = workspaceTransactions
        let wsCats = workspaceCategories
        let wsAccs = workspaceAccounts
        let wsBills = workspaceBills
        let code = currencyCode
        let start = cycleStart
        let next = nextCycle
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let assets = wsAccs.reduce(0) { $0 + $1.balance }
        let budget = wsCats.reduce(0) { $0 + $1.budget }

        var expensesTotal = 0.0
        var incomeTotal = 0.0
        var expensesList: [FinanceTransaction] = []
        var cycleTxs: [FinanceTransaction] = []

        for tx in wsTxs where tx.date >= start && tx.date < next {
            cycleTxs.append(tx)
            if tx.isRegularExpense {
                expensesTotal += tx.effectivePersonalAmount
                expensesList.append(tx)
            } else if tx.isRegularIncome {
                incomeTotal += tx.amount
            }
        }

        let expenses = Int(expensesTotal.rounded())
        let income = Int(incomeTotal.rounded())
        let netFlow = income - expenses

        let daysLeft = max(calendar.dateComponents([.day], from: today, to: next).day ?? 1, 1)
        let elapsed = max((calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1, 1)
        let dailyAvg = expenses / elapsed

        let trackedCats = wsCats.filter { $0.trackInSafeToSpend && $0.budget > 0 }
        var categorySafeItems: [CategorySafeToSpendItem] = []
        var trackedTodaySpentTotal = 0.0
        var trackedBaselineExpensesTotal = 0.0

        for cat in trackedCats {
            var catBaselineExpenses = 0.0
            var catTotalCycleSpent = 0.0
            var catSpentToday = 0.0
            for tx in expensesList where tx.categoryName == cat.name {
                let personalAmt = tx.effectivePersonalAmount
                catTotalCycleSpent += personalAmt
                if calendar.isDate(tx.date, inSameDayAs: today) {
                    catSpentToday += personalAmt
                } else {
                    catBaselineExpenses += personalAmt
                }
            }
            trackedTodaySpentTotal += catSpentToday
            trackedBaselineExpensesTotal += catBaselineExpenses

            let effectiveCatBudget = BudgetShiftCalculator.effectiveBudget(for: cat, shifts: budgetShifts, cycleStartDate: start, cycleEndDate: next, calendar: calendar)
            let catBaseline = Int(catBaselineExpenses.rounded())
            let catSafeDaily = max(effectiveCatBudget - catBaseline, 0) / daysLeft
            let catRemaining = max(effectiveCatBudget - Int(catTotalCycleSpent.rounded()), 0)
            let catColor = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
            categorySafeItems.append(
                CategorySafeToSpendItem(
                    id: cat.name,
                    name: cat.name,
                    icon: cat.icon,
                    color: catColor,
                    safePerDay: catSafeDaily,
                    remainingBudget: catRemaining,
                    totalBudget: effectiveCatBudget,
                    spentToday: Int(catSpentToday.rounded())
                )
            )
        }

        let effectiveSafeDaily: Int
        let effectiveTotalBudget: Int
        let effectiveDailyAvg: Int
        let effectiveSpentToday: Int

        if !trackedCats.isEmpty {
            let trackedBudget = trackedCats.reduce(0) { $0 + BudgetShiftCalculator.effectiveBudget(for: $1, shifts: budgetShifts, cycleStartDate: start, cycleEndDate: next, calendar: calendar) }
            effectiveTotalBudget = trackedBudget
            let baseline = Int(trackedBaselineExpensesTotal.rounded())
            effectiveSafeDaily = max(trackedBudget - baseline, 0) / daysLeft
            let totalTrackedExpenses = Int((trackedBaselineExpensesTotal + trackedTodaySpentTotal).rounded())
            effectiveDailyAvg = totalTrackedExpenses / elapsed
            effectiveSpentToday = Int(trackedTodaySpentTotal.rounded())
        } else {
            var baselineCycleExpensesTotal = 0.0
            var allTodayExpensesTotal = 0.0
            for tx in expensesList {
                let personalAmt = tx.effectivePersonalAmount
                if calendar.isDate(tx.date, inSameDayAs: today) {
                    allTodayExpensesTotal += personalAmt
                } else {
                    baselineCycleExpensesTotal += personalAmt
                }
            }
            let baselineCycleExpenses = Int(baselineCycleExpensesTotal.rounded())
            effectiveSafeDaily = max(budget - baselineCycleExpenses, 0) / daysLeft
            effectiveTotalBudget = budget
            effectiveDailyAvg = dailyAvg
            effectiveSpentToday = Int(allTodayExpensesTotal.rounded())
        }

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: assets,
            cycleStart: start,
            transactions: cycleTxs
        )

        var topItems: [TopCategoryItem] = []
        if expensesTotal > 0 {
            let categoriesByName = Dictionary(wsCats.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            let byCategory = Dictionary(grouping: expensesList, by: \.categoryName)
            for (name, entries) in byCategory {
                let amount = Int(entries.reduce(0.0) { $0 + $1.effectivePersonalAmount }.rounded())
                let catModel = categoriesByName[name]
                let icon = catModel?.icon ?? "tag.fill"
                let color = CategoryStyle.color(named: catModel?.colorName, categoryName: name)
                let pct = Double(amount) / expensesTotal
                topItems.append(TopCategoryItem(name: name, amount: amount, icon: icon, color: color, percentage: pct))
            }
            topItems.sort { $0.amount > $1.amount }
        }

        let activeUpcomingDays = UpcomingBillsWindow.normalizedDays(upcomingWindowDays)
        let upcomingBills = UpcomingBillsWindow.filter(wsBills, days: activeUpcomingDays, relativeTo: today, calendar: calendar)
        let upcomingTotal = upcomingBills.reduce(0) { $0 + $1.amount }
        let earliestBill = upcomingBills.first ?? UpcomingBillsWindow.earliestUpcoming(from: wsBills, relativeTo: today, calendar: calendar)

        let wsSplits = workspaceSplits
        let totalOwedToMe = Int(wsSplits.reduce(0.0) { $0 + $1.totalOwedToMe }.rounded())
        let unsettledSplitsCount = wsSplits.filter { !$0.isFullySettled }.count
        let splitPersonSummaries = ExpenseSplitService.personSummaries(from: wsSplits)

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                SafeToSpendBentoCard(
                    safePerDay: effectiveSafeDaily,
                    dailyAverage: effectiveDailyAvg,
                    currencyCode: code,
                    totalBudget: effectiveTotalBudget,
                    spentToday: effectiveSpentToday,
                    daysRemaining: daysLeft,
                    categories: categorySafeItems
                )

                Button {
                    withAnimation(.biloTab) {
                        selectedTab = .bills
                    }
                } label: {
                    UpcomingBillsBentoCard(
                        totalDue: upcomingTotal,
                        billCount: upcomingBills.count,
                        earliestBill: earliestBill,
                        currencyCode: code,
                        windowDays: activeUpcomingDays
                    )
                }
                .buttonStyle(.biloSpring(scale: 0.98))
            }

            HStack(spacing: 12) {
                CashFlowBentoCard(
                    netAmount: netFlow,
                    income: income,
                    expenses: expenses,
                    currencyCode: code
                )

                NetWorthBentoCard(
                    totalAssets: assets,
                    accountCount: wsAccs.count,
                    currencyCode: code,
                    history: history
                )
            }

            Button {
                showingSplits = true
            } label: {
                OwedToYouBentoCard(
                    totalOwed: totalOwedToMe,
                    personSummaries: splitPersonSummaries,
                    unsettledSplitCount: unsettledSplitsCount,
                    currencyCode: code
                )
            }
            .buttonStyle(.biloSpring(scale: 0.99))

            Button {
                showingBudgets = true
            } label: {
                TopCategoriesBentoCard(
                    items: topItems,
                    totalExpenses: expenses,
                    currencyCode: code
                )
            }
            .buttonStyle(.biloSpring(scale: 0.99))
        }
    }

    private var accountsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            totalAssetsCard
            if workspaceAccounts.isEmpty {
                EmptyStateCard(icon: "creditcard", message: "No accounts yet")
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your accounts")
                        .font(.cabin(size: 18, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .padding(.top, 4)

                    VStack(spacing: 11) {
                        ForEach(workspaceAccounts) { account in
                            AccountCard(
                                name: account.name,
                                kind: "\(account.kind) · \(currencyCode)",
                                balance: TodayWidgetFormatter.formatCurrency(account.balance, code: currencyCode),
                                symbol: CategoryStyle.accountIcon(forKind: account.kind),
                                tint: CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
                            ) {
                                editingAccount = AccountBalanceTarget(account: account)
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                        }
                    }
                    .animation(.biloData, value: workspaceAccounts.map(\.persistentModelID))
                }
            }
        }
    }

    private var totalAssetsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Total assets")
                        .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    Text(totalAssets, format: .currency(code: currencyCode).locale(TodayWidgetFormatter.locale(for: currencyCode)).precision(.fractionLength(0)))
                        .font(.cabin(size: 33, weight: .bold)).tracking(-0.6).foregroundStyle(Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .contentTransition(.numericText())
                        .animation(.biloData, value: totalAssets)
                }
                Spacer(minLength: 4)
            }
        }
        .padding(18)
        .background(Palette.fluidWash(primary: Palette.accent, secondary: Color.white, cornerRadius: 22))
    }

    private var totalAssets: Int { workspaceAccounts.reduce(0) { $0 + $1.balance } }
    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        activeWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: .now, rule: cycleRule)
    }
    private var nextCycle: Date {
        FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule)
    }

    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton(.overview)
            tabButton(.activity)

            Button { showingAdd = true } label: {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Palette.accent, Palette.accent.opacity(0.82)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                        )
                        .frame(width: 44, height: 44)
                        .shadow(color: Palette.accent.opacity(0.38), radius: 8, x: 0, y: 3)

                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.paper)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .contentShape(Rectangle())
            }
            .buttonStyle(.biloSpring(scale: 0.90))
            .accessibilityLabel("Add transaction")

            tabButton(.bills)
            tabButton(.accounts)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(Palette.cardElevated)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.20), location: 0.0),
                                    .init(color: Color.white.opacity(0.06), location: 0.45),
                                    .init(color: Color.white.opacity(0.02), location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.50), radius: 18, x: 0, y: 8)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            withAnimation(.biloTab) {
                selectedTab = tab
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                    .scaleEffect(isSelected ? 1.07 : 1.0)
                Text(tab.rawValue)
                    .font(.cabin(size: 10, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Palette.ink : Palette.muted.opacity(0.70))
            .animation(.biloSelection, value: isSelected)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloSpring(scale: 0.93))
    }
}

#Preview {
    MainTabView()
}
