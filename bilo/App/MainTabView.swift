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
    @State private var showingSettings = false
    @State private var showingBudgets = false
    @State private var editingAccount: AccountBalanceTarget?
    @Query private var accounts: [FinanceAccount]
    @Query private var categories: [FinanceCategory]
    @Query private var transactions: [FinanceTransaction]
    @Query private var preferences: [FinancePreferences]
    @Query(sort: \FinanceBill.dueDate) private var bills: [FinanceBill]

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
        .onAppear {
            syncWidgetSnapshot()
            DraftExpenseStore.shared.reload()
            if appState.showingAddTransaction {
                showingAdd = true
                appState.showingAddTransaction = false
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
        .onChange(of: preferences) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: activeWorkspaceIdString) { _, _ in
            syncWidgetSnapshot()
        }
    }

    private func syncWidgetSnapshot() {
        TodayWidgetDataManager.shared.update(
            transactions: workspaceTransactions,
            categories: workspaceCategories,
            preferences: preferences.first,
            currencyOverride: currencyCode,
            workspaceColorName: activeWorkspace?.colorName,
            workspaceId: activeWorkspace?.id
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

    private var safeToSpendAndUpcomingRow: some View {
        HStack(spacing: 12) {
            SafeToSpendBentoCard(
                safePerDay: safeToSpendPerDay,
                dailyAverage: dailyAverage,
                currencyCode: currencyCode,
                totalBudget: totalBudget
            )

            Button {
                withAnimation(.biloTab) {
                    selectedTab = .bills
                }
            } label: {
                UpcomingBillsBentoCard(
                    totalDue: upcomingBillsTotal,
                    billCount: next30DaysBills.count,
                    earliestBill: next30DaysBills.first,
                    currencyCode: currencyCode
                )
            }
            .buttonStyle(.biloSpring(scale: 0.98))
        }
    }

    private var cashFlowAndNetWorthRow: some View {
        HStack(spacing: 12) {
            CashFlowBentoCard(
                netAmount: netCashFlow,
                income: cycleIncome,
                expenses: cycleExpenses,
                currencyCode: currencyCode
            )

            NetWorthBentoCard(
                totalAssets: totalAssets,
                accountCount: workspaceAccounts.count,
                currencyCode: currencyCode,
                history: netWorthHistory
            )
        }
    }

    private var topCategoriesCard: some View {
        Button {
            showingBudgets = true
        } label: {
            TopCategoriesBentoCard(
                items: topCategoryItems,
                totalExpenses: cycleExpenses,
                currencyCode: currencyCode
            )
        }
        .buttonStyle(.biloSpring(scale: 0.99))
    }

    private var overviewSummaryGrid: some View {
        VStack(spacing: 12) {
            safeToSpendAndUpcomingRow
            cashFlowAndNetWorthRow
            topCategoriesCard
        }
    }

    private var sectionContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            switch selectedTab {
            case .overview: overviewContent
            case .activity: ActivityView()
            case .bills: BillsView()
            case .accounts: accountsContent
            }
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
                            AccountCard(name: account.name, kind: "\(account.kind) · \(currencyCode)", balance: formattedBalance(account.balance), symbol: symbol(for: account.kind), tint: account.colorName.map { CategoryStyle.color(named: $0) } ?? accountTint(for: account.kind)) {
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
                    Text(totalAssets, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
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
    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: .now, startDay: preferences.first?.cycleStartDay ?? 1)
    }

    private var netWorthHistory: [Int] {
        NetWorthHistoryCalculator.calculateDailyNetWorth(
            currentTotalAssets: totalAssets,
            cycleStart: cycleStart,
            transactions: cycleTransactions
        )
    }

    private var cycleTransactions: [FinanceTransaction] {
        workspaceTransactions.filter {
            FinanceMonthCycle.contains($0.date, cycleStarting: cycleStart, startDay: preferences.first?.cycleStartDay ?? 1)
        }
    }

    private var cycleExpenses: Int {
        Int(cycleTransactions.filter {
            $0.type == "Expense" && $0.title != "Balance adjustment" && $0.title != "Initial balance"
        }.reduce(0) { $0 + $1.amount }.rounded())
    }

    private var cycleIncome: Int {
        Int(cycleTransactions.filter {
            $0.type == "Income" && $0.title != "Balance adjustment" && $0.title != "Initial balance"
        }.reduce(0) { $0 + $1.amount }.rounded())
    }

    private var netCashFlow: Int { cycleIncome - cycleExpenses }

    private var daysRemaining: Int {
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, startDay: preferences.first?.cycleStartDay ?? 1)
        return max(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: nextCycle).day ?? 1, 1)
    }

    private var cycleLength: Int {
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, startDay: preferences.first?.cycleStartDay ?? 1)
        return max(Calendar.current.dateComponents([.day], from: cycleStart, to: nextCycle).day ?? 30, 1)
    }

    private var elapsedDays: Int {
        let dayCount = Calendar.current.dateComponents([.day], from: cycleStart, to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return max(dayCount + 1, 1)
    }

    private var dailyAverage: Int {
        cycleExpenses / max(elapsedDays, 1)
    }

    private var totalBudget: Int {
        workspaceCategories.reduce(0) { $0 + $1.budget }
    }

    private var safeToSpendPerDay: Int {
        return max(totalBudget - cycleExpenses, 0) / daysRemaining
    }

    private var next30DaysBills: [FinanceBill] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 35, to: start) ?? start
        return workspaceBills.filter { bill in
            let due = calendar.startOfDay(for: bill.dueDate)
            return due >= start && due <= end
        }.sorted { $0.dueDate < $1.dueDate }
    }

    private var upcomingBillsTotal: Int {
        next30DaysBills.reduce(0) { $0 + $1.amount }
    }

    private var topCategoryItems: [TopCategoryItem] {
        let expensesList = cycleTransactions.filter {
            $0.type == "Expense" && $0.title != "Balance adjustment" && $0.title != "Initial balance"
        }
        let total = expensesList.reduce(0.0) { $0 + $1.amount }
        guard total > 0 else { return [] }

        let byCategory = Dictionary(grouping: expensesList, by: \.categoryName)
        var list: [TopCategoryItem] = []
        for (name, entries) in byCategory {
            let amount = Int(entries.reduce(0.0) { $0 + $1.amount }.rounded())
            let catModel = workspaceCategories.first { $0.name == name }
            let icon = catModel?.icon ?? "tag.fill"
            let color = CategoryStyle.color(named: catModel?.colorName, categoryName: name)
            let pct = Double(amount) / total
            list.append(TopCategoryItem(name: name, amount: amount, icon: icon, color: color, percentage: pct))
        }
        return list.sorted { $0.amount > $1.amount }
    }

    private func formattedBalance(_ amount: Int) -> String {
        amount.formatted(.currency(code: currencyCode).locale(currencyCode == "IDR" ? Locale(identifier: "id_ID") : .current).precision(.fractionLength(0)))
    }

    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencyLocale: Locale { currencyCode == "IDR" ? Locale(identifier: "id_ID") : .current }

    private func accountTint(for kind: String) -> Color {
        switch kind {
        case "Cash": Palette.lime
        case "E-wallet": Palette.coral
        case "Savings": Palette.green
        default: Palette.system
        }
    }

    private func symbol(for kind: String) -> String {
        switch kind {
        case "Cash": return "banknote.fill"
        case "E-wallet": return "wallet.pass.fill"
        case "Savings": return "building.columns.fill"
        default: return "creditcard.fill"
        }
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
