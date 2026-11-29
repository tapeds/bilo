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
    @State private var inspectingCreditAccount: AccountBalanceTarget?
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

    private var workspaceTransactions: [FinanceTransaction] { transactions.scoped(to: activeWorkspace) }
    private var workspaceCategories: [FinanceCategory] { categories.scoped(to: activeWorkspace) }
    private var workspaceAccounts: [FinanceAccount] { accounts.scoped(to: activeWorkspace) }
    private var workspaceBills: [FinanceBill] { bills.scoped(to: activeWorkspace) }
    private var workspaceSplits: [FinanceExpenseSplit] { expenseSplits.scoped(to: activeWorkspace) }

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
        .sheet(item: $inspectingCreditAccount, onDismiss: syncWidgetSnapshot) { target in
            CreditAccountDetailSheet(account: target.account)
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
                CreditNotificationManager.rescheduleReminders(from: modelContext)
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
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let progress = FinanceMonthCycle.cycleProgress(asOf: .now, rule: cycleRule, calendar: calendar)

        let assets = wsAccs.reduce(0) { $0 + $1.balance }
        let spending = CycleSpendingSummary.compute(transactions: wsTxs, cycleStart: progress.start, cycleEnd: progress.nextStart)
        let expenses = spending.totalExpenses
        let income = spending.totalIncome
        let netFlow = spending.netFlow

        let safe = SafeToSpendCalculator.compute(
            transactions: wsTxs,
            categories: wsCats,
            shifts: budgetShifts,
            cycleProgress: progress,
            referenceDate: .now,
            calendar: calendar
        )
        let categorySafeItems: [CategorySafeToSpendItem] = safe.categoryMetrics.map { m in
            CategorySafeToSpendItem(
                id: m.name,
                name: m.name,
                icon: m.icon,
                color: CategoryStyle.color(named: m.colorName, categoryName: m.name),
                safePerDay: m.safePerDay,
                remainingBudget: m.remainingBudget,
                totalBudget: m.totalBudget,
                spentToday: m.spentToday
            )
        }
        let effectiveSafeDaily = safe.safePerDay
        let effectiveTotalBudget = safe.totalBudget
        let effectiveDailyAvg = safe.dailyAverage
        let effectiveSpentToday = safe.spentToday
        let daysLeft = safe.daysRemaining

        let history = NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: assets,
            cycleStart: progress.start,
            transactions: spending.cycleTransactions
        )

        var topItems: [TopCategoryItem] = []
        if spending.totalExpensesDouble > 0 {
            let categoriesByName = Dictionary(wsCats.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            for (name, amount) in spending.spentByCategory {
                let catModel = categoriesByName[name]
                let icon = catModel?.icon ?? CategoryStyle.fallbackIcon(forCategoryName: name)
                let color = CategoryStyle.color(named: catModel?.colorName, categoryName: name)
                let pct = Double(amount) / spending.totalExpensesDouble
                topItems.append(TopCategoryItem(name: name, amount: amount, icon: icon, color: color, percentage: pct))
            }
            topItems.sort { $0.amount > $1.amount }
        }

        let activeUpcomingDays = UpcomingBillsWindow.normalizedDays(upcomingWindowDays)
        let upcomingBills = UpcomingBillsWindow.filter(wsBills, days: activeUpcomingDays, relativeTo: today, calendar: calendar)
        let upcomingCredit = CreditAccountCalculator.upcomingObligations(
            accounts: wsAccs,
            transactions: wsTxs,
            days: activeUpcomingDays,
            relativeTo: today,
            calendar: calendar
        )
        let allCredit = CreditAccountCalculator.allActiveObligations(
            accounts: wsAccs,
            transactions: wsTxs,
            relativeTo: today,
            calendar: calendar
        )
        let upcomingTotal = upcomingBills.reduce(0) { $0 + $1.amount } + upcomingCredit.reduce(0) { $0 + $1.amount }
        let upcomingCount = upcomingBills.count + upcomingCredit.count
        let earliestBill = upcomingBills.first ?? UpcomingBillsWindow.earliestUpcoming(from: wsBills, relativeTo: today, calendar: calendar)
        let earliestCredit = upcomingCredit.first ?? allCredit.first

        let resolvedEarliest: (title: String, dueDate: Date)? = {
            switch (earliestBill, earliestCredit) {
            case let (b?, c?):
                return b.dueDate <= c.dueDate ? (b.title, b.dueDate) : (c.title, c.dueDate)
            case let (b?, nil):
                return (b.title, b.dueDate)
            case let (nil, c?):
                return (c.title, c.dueDate)
            case (nil, nil):
                return nil
            }
        }()

        let wsSplits = workspaceSplits
        let totalOwedToMe = wsSplits.reduce(0.0) { $0 + $1.totalOwedToMe }.roundedInt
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
                        billCount: upcomingCount,
                        earliestBill: earliestBill,
                        earliestTitle: resolvedEarliest?.title,
                        earliestDueDate: resolvedEarliest?.dueDate,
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

    private var liquidAccounts: [FinanceAccount] {
        workspaceAccounts.filter { !$0.isCreditAccount }
    }

    private var creditAccounts: [FinanceAccount] {
        workspaceAccounts.filter(\.isCreditAccount)
    }

    private var totalLiquidAssets: Int {
        liquidAccounts.reduce(0) { $0 + $1.balance }
    }

    private var totalCreditOwed: Int {
        creditAccounts.reduce(0) { $0 + $1.owedAmount }
    }

    private var accountsContent: some View {
        let wsTxs = workspaceTransactions
        let hasCredit = !creditAccounts.isEmpty
        return VStack(alignment: .leading, spacing: 16) {
            totalAssetsCard
            if workspaceAccounts.isEmpty {
                EmptyStateCard(icon: "creditcard", message: "No accounts yet")
            } else {
                if !liquidAccounts.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Your accounts")
                            .font(.cabin(size: 18, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.top, 4)

                        VStack(spacing: 11) {
                            ForEach(liquidAccounts) { account in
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
                        .animation(.biloData, value: liquidAccounts.map(\.persistentModelID))
                    }
                }

                if hasCredit {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Credit & PayLater")
                                .font(.cabin(size: 18, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            if totalCreditOwed > 0 {
                                Text("\(MoneyFormatter.formatCompactCurrency(totalCreditOwed, code: currencyCode)) owed")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.yellow)
                            }
                        }
                        .padding(.top, 4)

                        VStack(spacing: 11) {
                            ForEach(creditAccounts) { account in
                                let summary = CreditAccountCalculator.summarize(
                                    account: account,
                                    transactions: wsTxs
                                )
                                CreditAccountCard(
                                    summary: summary,
                                    currencyCode: currencyCode,
                                    tint: CategoryStyle.accountTint(forKind: account.kind, colorName: account.colorName)
                                ) {
                                    inspectingCreditAccount = AccountBalanceTarget(account: account)
                                }
                                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                            }
                        }
                        .animation(.biloData, value: creditAccounts.map(\.persistentModelID))
                    }
                }
            }
        }
    }

    private var totalAssetsCard: some View {
        let hasCredit = !creditAccounts.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(hasCredit ? "Net worth" : "Total assets")
                        .font(.cabin(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    Text(totalAssets, format: .currency(code: currencyCode).locale(TodayWidgetFormatter.locale(for: currencyCode)).precision(.fractionLength(0)))
                        .font(.cabin(size: 33, weight: .bold)).tracking(-0.6).foregroundStyle(Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .contentTransition(.numericText())
                        .animation(.biloData, value: totalAssets)

                    if hasCredit {
                        HStack(spacing: 6) {
                            Text("Assets \(MoneyFormatter.formatCompactCurrency(totalLiquidAssets, code: currencyCode))")
                                .foregroundStyle(Palette.muted)
                            Text("·")
                                .foregroundStyle(Palette.muted.opacity(0.6))
                            Text("Credit \(MoneyFormatter.formatCompactCurrency(totalCreditOwed, code: currencyCode))")
                                .foregroundStyle(totalCreditOwed > 0 ? Palette.yellow : Palette.muted)
                        }
                        .font(.cabin(size: 12, weight: .semibold))
                    }
                }
                Spacer(minLength: 4)
            }
        }
        .padding(18)
        .background(Palette.fluidWash(primary: Palette.accent, secondary: Color.white, cornerRadius: 22))
    }

    private var totalAssets: Int { workspaceAccounts.reduce(0) { $0 + $1.balance } }
    private var cycleRule: CycleRule {
        WorkspaceManager.resolvedCycleRule(workspace: activeWorkspace, preferences: preferences.first)
    }
    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: activeWorkspace, preferences: preferences.first)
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
