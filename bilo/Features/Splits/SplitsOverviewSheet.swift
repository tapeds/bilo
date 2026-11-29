import SwiftUI
import SwiftData
import UIKit

struct SplitsOverviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FinanceExpenseSplit.date, order: .reverse) private var allSplits: [FinanceExpenseSplit]
    @Query private var accounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    var workspaceId: UUID? = nil

    @State private var selectedTab: SplitsTab = .byPerson
    @State private var showSettled: Bool = false
    @State private var settleTarget: SettleTarget? = nil
    @State private var copiedSplitId: UUID? = nil
    @Namespace private var tabNamespace

    private enum SplitsTab: String, CaseIterable {
        case byPerson = "By Person"
        case byExpense = "By Expense"
    }

    private var targetWorkspace: FinanceWorkspace? {
        if let workspaceId {
            return workspaces.first { $0.id == workspaceId }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedSplits: [FinanceExpenseSplit] {
        allSplits.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedAccounts: [FinanceAccount] {
        accounts.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    private var totalOwed: Int {
        Int(scopedSplits.reduce(0.0) { $0 + $1.totalOwedToMe }.rounded())
    }

    private var personSummaries: [SplitPersonSummary] {
        let all = ExpenseSplitService.personSummaries(from: scopedSplits)
        return showSettled ? all : all.filter { $0.totalOwed >= 0.5 }
    }

    private var displayedSplits: [FinanceExpenseSplit] {
        showSettled ? scopedSplits : scopedSplits.filter { !$0.isFullySettled }
    }

    private func formatMoney(_ value: Double) -> String {
        TodayWidgetFormatter.formatCurrency(Int(value.rounded()), code: currencyCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    headerCard
                    tabPicker

                    HStack {
                        Text(selectedTab == .byPerson ? "People" : "Split expenses")
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        Button {
                            withAnimation(.biloSelection) { showSettled.toggle() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: showSettled ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Show settled")
                                    .font(.cabin(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(showSettled ? Palette.accent : Palette.muted)
                        }
                        .buttonStyle(.plain)
                    }

                    if selectedTab == .byPerson {
                        byPersonList
                    } else {
                        byExpenseList
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Group Splits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
        .sheet(item: $settleTarget) { target in
            SettleSplitSheet(
                target: target,
                accounts: scopedAccounts,
                currencyCode: currencyCode
            )
        }
    }

    private var headerCard: some View {
        let openPeopleCount = ExpenseSplitService.personSummaries(from: scopedSplits).filter { $0.totalOwed >= 0.5 }.count
        return VStack(alignment: .leading, spacing: 6) {
            Text("Total owed to you")
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Text(TodayWidgetFormatter.formatCurrency(totalOwed, code: currencyCode))
                .font(.cabin(size: 32, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(
                openPeopleCount == 0
                    ? "Everyone is settled up"
                    : "\(openPeopleCount) \(openPeopleCount == 1 ? "person owes" : "people owe") you across \(scopedSplits.filter { !$0.isFullySettled }.count) open splits"
            )
            .font(.cabin(size: 13, weight: .medium))
            .foregroundStyle(openPeopleCount == 0 ? Palette.green : Palette.muted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.fluidWash(primary: Palette.yellow, secondary: Palette.accent, cornerRadius: 22))
    }

    private var tabPicker: some View {
        HStack(spacing: 6) {
            ForEach(SplitsTab.allCases, id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.biloSelection) { selectedTab = tab }
                } label: {
                    Text(tab.rawValue)
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            ZStack {
                                if isSelected {
                                    Capsule()
                                        .fill(Palette.accent.opacity(0.20))
                                        .overlay(Capsule().stroke(Palette.accent.opacity(0.6), lineWidth: 1))
                                        .matchedGeometryEffect(id: "splitsOverviewTab", in: tabNamespace)
                                }
                            }
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Palette.card, in: Capsule())
        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
    }

    @ViewBuilder
    private var byPersonList: some View {
        if personSummaries.isEmpty {
            EmptyStateCard(
                icon: "checkmark.seal",
                message: showSettled ? "No group splits yet. Toggle Split when adding an expense." : "Everyone is all settled up!"
            )
        } else {
            VStack(spacing: 12) {
                ForEach(personSummaries) { person in
                    personCard(person)
                }
            }
        }
    }

    private func personCard(_ person: SplitPersonSummary) -> some View {
        let personSplits = scopedSplits.filter { split in
            split.participants.contains { $0.name.localizedCaseInsensitiveCompare(person.name) == .orderedSame }
        }
        let isSettled = person.totalOwed < 0.5

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Circle()
                    .fill((isSettled ? Palette.green : Palette.yellow).opacity(0.18))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Text(String(person.name.prefix(1)).uppercased())
                            .font(.cabin(size: 16, weight: .bold))
                            .foregroundStyle(isSettled ? Palette.green : Palette.yellow)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name)
                        .font(.cabin(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                    Text(
                        isSettled
                            ? "Settled · Paid \(formatMoney(person.totalRepaid))"
                            : "\(person.unsettledCount) open \(person.unsettledCount == 1 ? "split" : "splits")"
                    )
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(isSettled ? Palette.green : Palette.muted)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(isSettled ? "Paid" : formatMoney(person.totalOwed))
                        .font(.cabin(size: 18, weight: .bold))
                        .foregroundStyle(isSettled ? Palette.green : Palette.ink)
                    if !isSettled {
                        Text("owed")
                            .font(.cabin(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.yellow)
                    }
                }
            }

            if !isSettled {
                Button {
                    settleTarget = .person(name: person.name, splits: personSplits, totalOwed: person.totalOwed)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text("Settle \(formatMoney(person.totalOwed))")
                            .font(.cabin(size: 15, weight: .bold))
                    }
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.biloSpring(scale: 0.97))
            }

            // Individual unsettled splits for this person
            let relevantSplits = showSettled ? personSplits : personSplits.filter { split in
                split.participants.contains { !$0.isSettled && $0.name.localizedCaseInsensitiveCompare(person.name) == .orderedSame }
            }
            if !relevantSplits.isEmpty {
                Divider().overlay(Palette.line.opacity(0.45))
                VStack(spacing: 6) {
                    ForEach(relevantSplits) { split in
                        if let participant = split.participants.first(where: { $0.name.localizedCaseInsensitiveCompare(person.name) == .orderedSame }) {
                            Button {
                                guard !participant.isSettled else { return }
                                settleTarget = .participant(split: split, participant: participant)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(split.transactionTitle)
                                            .font(.cabin(size: 13, weight: .semibold))
                                            .foregroundStyle(Palette.ink)
                                        Text(split.date.formatted(.dateTime.month(.abbreviated).day()))
                                            .font(.cabin(size: 11, weight: .medium))
                                            .foregroundStyle(Palette.muted)
                                    }
                                    Spacer()
                                    if participant.isSettled {
                                        Text("Paid")
                                            .font(.cabin(size: 12, weight: .semibold))
                                            .foregroundStyle(Palette.green)
                                    } else {
                                        Text(formatMoney(participant.remainingAmount))
                                            .font(.cabin(size: 13, weight: .bold))
                                            .foregroundStyle(Palette.yellow)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(Palette.muted)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Palette.paper.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.biloSpring(scale: 0.98))
                            .disabled(participant.isSettled)
                        }
                    }
                }
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }

    @ViewBuilder
    private var byExpenseList: some View {
        if displayedSplits.isEmpty {
            EmptyStateCard(
                icon: "doc.text",
                message: showSettled ? "No split expenses recorded yet." : "No unsettled split expenses."
            )
        } else {
            VStack(spacing: 12) {
                ForEach(displayedSplits) { split in
                    expenseSplitCard(split)
                }
            }
        }
    }

    private func expenseSplitCard(_ split: FinanceExpenseSplit) -> some View {
        let shareText = ExpenseSplitCalculator.formatBreakdownText(for: split, currencyCode: currencyCode)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(split.transactionTitle)
                        .font(.cabin(size: 16, weight: .bold))
                        .foregroundStyle(Palette.ink)
                    Text("\(split.date.formatted(.dateTime.month(.abbreviated).day())) · Paid \(formatMoney(split.totalAmount)) · My share \(formatMoney(split.myShare))")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        UIPasteboard.general.string = shareText
                        withAnimation(.biloSelection) { copiedSplitId = split.id }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                            if copiedSplitId == split.id {
                                withAnimation(.biloSelection) { copiedSplitId = nil }
                            }
                        }
                    } label: {
                        Image(systemName: copiedSplitId == split.id ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(copiedSplitId == split.id ? Palette.accent : Palette.muted)
                            .frame(width: 30, height: 30)
                            .background(Palette.paper.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)

                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .frame(width: 30, height: 30)
                            .background(Palette.paper.opacity(0.6), in: Circle())
                    }
                }
            }

            Divider().overlay(Palette.line.opacity(0.45))

            VStack(spacing: 8) {
                ForEach(split.participants) { p in
                    Button {
                        guard !p.isSettled else { return }
                        settleTarget = .participant(split: split, participant: p)
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name)
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                if p.paidAmount > 0.5 && !p.isSettled {
                                    Text("Paid \(formatMoney(p.paidAmount)) of \(formatMoney(p.computedAmount))")
                                        .font(.cabin(size: 11, weight: .medium))
                                        .foregroundStyle(Palette.green)
                                }
                            }
                            Spacer()
                            if p.isSettled {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13))
                                    Text("Paid")
                                        .font(.cabin(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(Palette.green)
                            } else {
                                HStack(spacing: 8) {
                                    Text(formatMoney(p.remainingAmount))
                                        .font(.cabin(size: 14, weight: .bold))
                                        .foregroundStyle(Palette.yellow)
                                    HStack(spacing: 4) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13, weight: .bold))
                                        Text("Settle")
                                            .font(.cabin(size: 13, weight: .bold))
                                    }
                                    .foregroundStyle(Palette.paper)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Palette.accent, in: Capsule())
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Palette.paper.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.biloSpring(scale: 0.98))
                    .disabled(p.isSettled)
                }
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }
}
