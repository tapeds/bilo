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
    @AppStorage(OnboardingStorage.completedKey) private var hasCompletedOnboarding: Bool = false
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

    private var hasExistingUserData: Bool {
        !accounts.isEmpty || !categories.isEmpty || !transactions.isEmpty || !bills.isEmpty
    }

    private var shouldShowOnboarding: Bool {
        OnboardingCoordinator.shouldShowOnboarding(
            hasCompletedFlag: hasCompletedOnboarding,
            hasExistingData: hasExistingUserData,
            isUITesting: ProcessInfo.processInfo.arguments.contains("--ui-testing")
        )
    }

    var body: some View {
        ZStack {
            if shouldShowOnboarding {
                OnboardingView {
                    withAnimation(.biloTab) {
                        hasCompletedOnboarding = true
                    }
                    syncWidgetSnapshot()
                }
                .transition(.opacity)
            } else {
                mainInterface
                    .transition(.opacity)
            }
        }
        .animation(.biloTab, value: shouldShowOnboarding)
        .onAppear {
            if hasExistingUserData && !hasCompletedOnboarding {
                hasCompletedOnboarding = true
            }
        }
    }

    private var mainInterface: some View {
        let snapshot = workspaceSnapshot
        return ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    Group {
                        switch selectedTab {
                        case .overview:
                            overviewContent(snapshot: snapshot)
                        case .activity:
                            ActivityView(
                                snapshot: snapshot,
                                fallbackStartDay: preferences.first?.cycleStartDay ?? 1
                            )
                        case .bills:
                            BillsView(
                                snapshot: snapshot,
                                upcomingWindowDays: upcomingWindowDays
                            )
                        case .accounts:
                            AccountsView(
                                snapshot: snapshot,
                                onEditAccount: { editingAccount = AccountBalanceTarget(account: $0) },
                                onInspectCreditAccount: { inspectingCreditAccount = AccountBalanceTarget(account: $0) }
                            )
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
        .sheet(isPresented: $showingAdd) { AddTransactionSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingSettings) { SettingsSheet() }
        .sheet(isPresented: $showingBudgets) { BudgetsSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingSplits) { SplitsOverviewSheet(workspaceId: activeWorkspace?.id) }
        .sheet(isPresented: $showingWorkspaceManager) {
            ManageWorkspacesSheet()
        }
        .sheet(isPresented: $showingAddAccount) { AccountEditorSheet(workspaceId: activeWorkspace?.id) }
        .sheet(item: $editingAccount) { target in
            AccountEditorSheet(account: target.account, workspaceId: activeWorkspace?.id)
        }
        .sheet(item: $inspectingCreditAccount) { target in
            CreditAccountDetailSheet(account: target.account)
        }
        .onAppear {
            let def = WorkspaceManager.ensureDefaultWorkspace(in: modelContext)
            if activeWorkspaceIdString.isEmpty {
                activeWorkspaceIdString = def.id.uuidString
            }
            FinanceSyncEngine.shared.handleLifecycleRefresh(in: modelContext)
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
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            FinanceSyncEngine.shared.handleLifecycleRefresh(in: modelContext)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            FinanceSyncEngine.shared.handleLifecycleRefresh(in: modelContext)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                FinanceSyncEngine.shared.handleLifecycleRefresh(in: modelContext)
                DraftExpenseStore.shared.reload()
            } else if newPhase == .background {
                syncWidgetSnapshot()
            }
        }
        .onChange(of: preferences) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: activeWorkspaceIdString) { _, _ in
            syncWidgetSnapshot()
        }
        .onChange(of: snapshot.cycleRule) { _, _ in
            syncWidgetSnapshot()
        }
    }

    private var workspaceSnapshot: WorkspaceSnapshot {
        WorkspaceSnapshot.build(
            workspace: activeWorkspace,
            preferences: preferences.first,
            transactions: transactions,
            categories: categories,
            accounts: accounts,
            bills: bills,
            shifts: budgetShifts,
            splits: expenseSplits
        )
    }

    private func syncWidgetSnapshot() {
        FinanceSyncEngine.shared.refreshWidget(from: workspaceSnapshot)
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

    private func overviewContent(snapshot: WorkspaceSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Button {
                showingBudgets = true
            } label: {
                BudgetCycleCard(
                    snapshot: snapshot,
                    fallbackStartDay: preferences.first?.cycleStartDay ?? 1
                )
            }
            .buttonStyle(.biloSpring(scale: 0.99))

            DraftExpenseReviewDropdown()

            overviewSummaryGrid(snapshot: snapshot)
        }
    }

    private func overviewSummaryGrid(snapshot: WorkspaceSnapshot) -> some View {
        let code = snapshot.currencyCode
        let assets = snapshot.totalAssets
        let spending = snapshot.spendingSummary
        let expenses = spending.totalExpenses
        let income = spending.totalIncome
        let netFlow = spending.netFlow

        let safe = snapshot.safeToSpend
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

        let topItems: [TopCategoryItem] = snapshot.topCategories.map { item in
            TopCategoryItem(
                name: item.name,
                amount: item.amount,
                icon: item.icon,
                color: CategoryStyle.color(named: item.colorName, categoryName: item.name),
                percentage: item.percentage
            )
        }

        let obligations = snapshot.upcomingObligations(windowDays: upcomingWindowDays)

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                SafeToSpendBentoCard(
                    safePerDay: safe.safePerDay,
                    dailyAverage: safe.dailyAverage,
                    currencyCode: code,
                    totalBudget: safe.totalBudget,
                    spentToday: safe.spentToday,
                    daysRemaining: safe.daysRemaining,
                    categories: categorySafeItems
                )

                Button {
                    withAnimation(.biloTab) {
                        selectedTab = .bills
                    }
                } label: {
                    UpcomingBillsBentoCard(
                        totalDue: obligations.totalAmount,
                        billCount: obligations.count,
                        earliestBill: obligations.earliestBill,
                        earliestTitle: obligations.earliest?.title,
                        earliestDueDate: obligations.earliest?.dueDate,
                        currencyCode: code,
                        windowDays: obligations.windowDays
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
                    accountCount: snapshot.accounts.count,
                    currencyCode: code,
                    history: snapshot.netWorthHistory
                )
            }

            Button {
                showingSplits = true
            } label: {
                OwedToYouBentoCard(
                    totalOwed: snapshot.totalOwedToMe,
                    personSummaries: snapshot.splitPersonSummaries,
                    unsettledSplitCount: snapshot.unsettledSplitsCount,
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
