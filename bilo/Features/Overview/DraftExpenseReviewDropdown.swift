import SwiftUI
import SwiftData

struct DraftExpenseReviewDropdown: View {
    @ObservedObject private var draftStore = DraftExpenseStore.shared

    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @Query private var savedCategories: [FinanceCategory]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    @State private var isExpanded: Bool
    @State private var reviewingDraft: DraftExpense?

    init(initiallyExpanded: Bool = false) {
        _isExpanded = State(initialValue: initiallyExpanded)
    }

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedDrafts: [DraftExpense] {
        draftStore.drafts(for: activeWorkspace)
    }

    private var scopedCategoryNames: [String] {
        savedCategories.scoped(to: activeWorkspace).map(\.name)
    }

    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    var body: some View {
        if !scopedDrafts.isEmpty {
            VStack(spacing: 0) {
                dropdownHeader(count: scopedDrafts.count)
                    .zIndex(1)

                if isExpanded {
                    VStack(spacing: 0) {
                        Divider()
                            .overlay(Palette.line.opacity(0.55))
                            .padding(.horizontal, 16)

                        VStack(spacing: 8) {
                            ForEach(scopedDrafts) { draft in
                                draftRow(draft)
                                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 12)
                        .animation(.biloData, value: scopedDrafts.map(\.id))
                    }
                    .clipped()
                    .transition(
                        .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .biloCard(cornerRadius: 18)
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            .sheet(item: $reviewingDraft) { draft in
                AddTransactionSheet(workspaceId: activeWorkspace?.id, draft: draft)
            }
        }
    }

    private func dropdownHeader(count: Int) -> some View {
        Button {
            withAnimation(.biloStep) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(Palette.yellow)
                    .frame(width: 8, height: 8)
                    .shadow(color: Palette.yellow.opacity(0.6), radius: 4)

                Text(count == 1 ? "1 draft to review" : "\(count) drafts to review")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .contentTransition(.numericText())

                Spacer(minLength: 8)

                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("overview.draftReviewDropdownButton")
    }

    private func draftRow(_ draft: DraftExpense) -> some View {
        let isIncome = draft.type == "Income"
        let tint = isIncome ? Palette.green : Palette.coral
        let icon = isIncome ? "arrow.down.left" : "arrow.up.right"
        let displayTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Untitled draft"
            : draft.title
        let matchedCategory = draft.resolvedCategoryName(expenseCategories: scopedCategoryNames)
        let subtitle = [draft.type, matchedCategory, formatDraftDate(draft.date)]
            .compactMap { $0 }
            .joined(separator: " · ")

        return Button {
            reviewingDraft = draft
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                        )
                        .frame(width: 34, height: 34)

                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayTitle)
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text("\(isIncome ? "+" : "−") \(MoneyFormatter.formatCurrency(draft.amount, code: currencyCode))")
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(isIncome ? Palette.green : Palette.ink)
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Palette.paper.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Palette.line.opacity(0.45), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloSpring(scale: 0.98))
    }

    private func formatDraftDate(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today, " + date.formatted(.dateTime.hour().minute())
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday, " + date.formatted(.dateTime.hour().minute())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }
}

#Preview {
    DraftExpenseReviewDropdown(initiallyExpanded: true)
        .padding()
        .background(Palette.paper)
        .preferredColorScheme(.dark)
        .onAppear {
            let store = DraftExpenseStore.shared
            if store.drafts.isEmpty {
                _ = store.addDraft(
                    DraftExpense(
                        title: "Miscellaneous",
                        amount: 33_000,
                        type: "Expense",
                        accountName: "BCA",
                        date: .now
                    )
                )
                _ = store.addDraft(
                    DraftExpense(
                        title: "Miscellaneous",
                        amount: 22_800,
                        type: "Income",
                        accountName: "BCA",
                        date: .now.addingTimeInterval(-120)
                    )
                )
            }
        }
}

