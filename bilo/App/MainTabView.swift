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
    @State private var selectedTab: AppTab = .overview
    @State private var showingAdd = false
    @State private var showingWorkspaceManager = false
    @State private var showingAddAccount = false
    @State private var workspaces = ["Everyday · IDR", "Japan trip · JPY"]
    @State private var selectedWorkspace = "Everyday · IDR"
    @State private var showingSettings = false
    @State private var editingAccount: AccountBalanceTarget?
    @Query private var accounts: [FinanceAccount]
    @Query private var categories: [FinanceCategory]
    @Query private var transactions: [FinanceTransaction]
    @Query private var preferences: [FinancePreferences]
    @AppStorage("overview.showSafeToSpend") private var showSafeToSpend = true
    @AppStorage("overview.showNetWorth") private var showNetWorth = true
    @AppStorage("overview.showTopCategories") private var showTopCategories = true
    @AppStorage("overview.showCashFlow") private var showCashFlow = true

    var body: some View {
        mainInterface
    }

    private var mainInterface: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if selectedTab == .overview {
                        overviewContent
                    } else {
                        sectionContent
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 30)
            }
            bottomBar
        }
        .background(Palette.paper.ignoresSafeArea())
        .tint(Palette.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingAdd) { AddTransactionSheet() }
        .sheet(isPresented: $showingSettings) { SettingsSheet() }
        .sheet(isPresented: $showingWorkspaceManager) {
            ManageWorkspacesSheet(workspaces: $workspaces, selectedWorkspace: $selectedWorkspace)
        }
        .sheet(isPresented: $showingAddAccount) { AccountEditorSheet() }
        .sheet(item: $editingAccount) { target in
            AccountEditorSheet(account: target.account)
        }
    }

    private var header: some View {
        ZStack {
            Group {
                if selectedTab == .overview {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.muted)
                        Menu {
                            ForEach(workspaces, id: \.self) { workspace in
                                Button {
                                    selectedWorkspace = workspace
                                } label: {
                                    if selectedWorkspace == workspace {
                                        Label(workspace, systemImage: "checkmark")
                                    } else {
                                        Text(workspace)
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
                            HStack(spacing: 6) {
                                Text(selectedWorkspace.components(separatedBy: " · ").first ?? selectedWorkspace)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(Palette.ink)
                        }
                        .accessibilityIdentifier("workspacePicker")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(selectedTab.rawValue)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                }
            }
            .frame(maxWidth: .infinity)

            HStack {
                Spacer()
                if selectedTab == .overview {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 42, height: 42)
                            .background(Palette.card, in: Circle())
                    }
                    .accessibilityLabel("Settings")
                } else if selectedTab == .accounts {
                    Button { showingAddAccount = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 42, height: 42)
                            .background(Palette.card, in: Circle())
                    }
                    .accessibilityLabel("Add account")
                }
            }
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 24) {
            BudgetCycleCard()
            overviewSummaryGrid
        }
    }

    private var overviewSummaryGrid: some View {
        VStack(spacing: 10) {
            if showSafeToSpend {
                OverviewSummaryCard(title: "Safe to spend", value: formattedBalance(safeToSpendPerDay), detail: "Per day", tint: Palette.system)
            }
            if showNetWorth {
                OverviewSummaryCard(title: "Net worth", value: formattedBalance(totalAssets), detail: "Across your accounts", tint: Palette.accent)
            }
            if showTopCategories {
                OverviewSummaryCard(title: "Top categories", value: topCategorySummary, detail: topCategoryDetail, tint: Palette.accent)
            }
            if showCashFlow {
                OverviewSummaryCard(title: "Cash flow", value: formattedBalance(netCashFlow), detail: "In \(formattedBalance(cycleIncome)) · out \(formattedBalance(cycleExpenses))", tint: Palette.accent)
            }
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
            if accounts.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "creditcard").font(.system(size: 27, weight: .medium)).foregroundStyle(Palette.muted)
                    Text("No accounts yet").font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 170)
                .padding(20)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Your accounts")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.ink)
                        .padding(.top, 4)

                    VStack(spacing: 11) {
                        ForEach(accounts) { account in
                            AccountCard(name: account.name, kind: "\(account.kind) · \(currencyCode)", balance: formattedBalance(account.balance), symbol: symbol(for: account.kind), tint: account.colorName.map { CategoryStyle.color(named: $0) } ?? accountTint(for: account.kind)) {
                                editingAccount = AccountBalanceTarget(account: account)
                            }
                        }
                    }
                }
            }
        }
    }

    private var totalAssetsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Total assets")
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    Text(totalAssets, format: .currency(code: currencyCode).locale(currencyLocale).precision(.fractionLength(0)))
                        .font(.system(size: 33, weight: .bold, design: .rounded)).tracking(-0.6).foregroundStyle(Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.72)
                }
                Spacer(minLength: 4)
            }
        }
        .padding(18)
        .background(Palette.fluidWash(primary: Palette.system, secondary: Palette.green, cornerRadius: 22))
    }

    private var totalAssets: Int { accounts.reduce(0) { $0 + $1.balance } }
    private var cycleStart: Date {
        FinanceMonthCycle.start(containing: .now, startDay: preferences.first?.cycleStartDay ?? 1)
    }

    private var cycleTransactions: [FinanceTransaction] {
        transactions.filter {
            FinanceMonthCycle.contains($0.date, cycleStarting: cycleStart, startDay: preferences.first?.cycleStartDay ?? 1)
        }
    }

    private var cycleExpenses: Int {
        Int(cycleTransactions.filter { $0.type == "Expense" }.reduce(0) { $0 + $1.amount }.rounded())
    }

    private var cycleIncome: Int {
        Int(cycleTransactions.filter { $0.type == "Income" }.reduce(0) { $0 + $1.amount }.rounded())
    }

    private var netCashFlow: Int { cycleIncome - cycleExpenses }

    private var safeToSpendPerDay: Int {
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, startDay: preferences.first?.cycleStartDay ?? 1)
        let remainingDays = max(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: nextCycle).day ?? 1, 1)
        return max(categories.reduce(0) { $0 + $1.budget } - cycleExpenses, 0) / remainingDays
    }

    private var topCategories: [(name: String, amount: Int)] {
        let byCategory = Dictionary(grouping: cycleTransactions.filter { $0.type == "Expense" }, by: \.categoryName)
        var totals: [(name: String, amount: Int)] = []
        for (name, entries) in byCategory {
            let totalAmount = entries.reduce(0.0) { partial, transaction in
                partial + transaction.amount
            }
            totals.append((name: name, amount: Int(totalAmount.rounded())))
        }
        return Array(totals.sorted { $0.amount > $1.amount }.prefix(2))
    }

    private var topCategorySummary: String {
        topCategories.first.map { "\($0.name) · \(formattedBalance($0.amount))" } ?? "No spending yet"
    }

    private var topCategoryDetail: String {
        topCategories.dropFirst().first.map { "\($0.name) · \(formattedBalance($0.amount))" } ?? "This cycle"
    }

    private func formattedBalance(_ amount: Int) -> String {
        amount.formatted(.currency(code: currencyCode).locale(currencyCode == "IDR" ? Locale(identifier: "id_ID") : .current).precision(.fractionLength(0)))
    }

    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }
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
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Palette.paper)
                    .frame(width: 48, height: 48)
                    .background(Palette.accent, in: Circle())
                    .frame(maxWidth: .infinity)
                    .frame(height: 55)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add transaction")
            tabButton(.bills)
            tabButton(.accounts)
        }
        .padding(.horizontal, 7)
        .padding(.top, 6)
        .background(Palette.card.shadow(color: Palette.ink.opacity(0.035), radius: 12, y: -4).ignoresSafeArea(edges: .bottom))
    }

    private func tabButton(_ tab: AppTab) -> some View {
                Button { withAnimation(.easeInOut(duration: 0.18)) { selectedTab = tab } } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.icon).font(.system(size: 19, weight: selectedTab == tab ? .semibold : .regular))
                        Text(tab.rawValue).font(.system(size: 11, weight: selectedTab == tab ? .semibold : .medium))
                    }
                    .foregroundStyle(selectedTab == tab ? Palette.system : Palette.muted.opacity(0.82))
                    .frame(maxWidth: .infinity).frame(height: 55)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
    }
}

#Preview {
    MainTabView()
}
