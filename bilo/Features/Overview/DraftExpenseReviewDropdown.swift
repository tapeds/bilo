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
                        ForEach(Array(scopedDrafts.enumerated()), id: \.element.id) { index, draft in
                            Rectangle()
                                .fill(Palette.hairline)
                                .frame(height: 1)
                                .padding(.horizontal, index == 0 ? 0 : 14)

                            draftRow(draft)
                                .transition(.opacity)
                        }
                    }
                    .animation(.biloData, value: scopedDrafts.map(\.id))
                    .clipped()
                    .transition(.opacity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .biloCard(cornerRadius: 14)
            .transition(.opacity)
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
                    .frame(width: 7, height: 7)

                Text(count == 1 ? "1 draft to review" : "\(count) drafts to review")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .contentTransition(.numericText())

                Spacer(minLength: 8)

                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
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
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayTitle)
                        .font(.cabin(size: 14, weight: .semibold))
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
                    .monospacedDigit()
                    .foregroundStyle(isIncome ? Palette.green : Palette.ink)
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted.opacity(0.7))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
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
}
