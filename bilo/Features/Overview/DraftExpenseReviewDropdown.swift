import SwiftUI
import SwiftData

struct DraftExpenseReviewDropdown: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var draftStore = DraftExpenseStore.shared

    @Query private var savedCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    @State private var isExpanded: Bool = false
    @State private var loadedDraftId: UUID?
    @State private var titleText: String = ""
    @State private var selectedCategory: String = "Food & dining"
    @State private var selectedAccount: String = ""

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedDrafts: [DraftExpense] {
        draftStore.drafts(for: activeWorkspace)
    }

    private var currentDraft: DraftExpense? {
        scopedDrafts.first
    }

    private var scopedCategories: [FinanceCategory] {
        savedCategories.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedAccounts: [FinanceAccount] {
        savedAccounts.filter { activeWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    private let fallbackExpenseCategories: [(name: String, icon: String, color: Color)] = [
        ("Food & dining", "fork.knife", Color(red: 0.91, green: 0.39, blue: 0.39)),
        ("Transport", "car.fill", Color(red: 0.23, green: 0.70, blue: 0.65)),
        ("Shopping", "bag.fill", Color(red: 0.22, green: 0.65, blue: 0.72)),
        ("Bills & Utilities", "bolt.fill", Color(red: 0.79, green: 0.67, blue: 0.32)),
        ("Subscriptions", "arrow.triangle.2.circlepath", Color(red: 0.67, green: 0.49, blue: 0.75)),
        ("Rent", "house.fill", Color(red: 0.35, green: 0.58, blue: 0.78)),
        ("Others", "ellipsis", Palette.muted)
    ]

    private var availableCategories: [(name: String, icon: String, color: Color)] {
        if scopedCategories.isEmpty {
            return fallbackExpenseCategories
        }
        return scopedCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    var body: some View {
        if let draft = currentDraft {
            VStack(spacing: 0) {
                dropdownHeader(draft: draft, count: scopedDrafts.count)

                if isExpanded {
                    Divider()
                        .overlay(Palette.line.opacity(0.55))
                        .padding(.horizontal, 16)

                    reviewForm(for: draft)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 10,
                    bottomLeadingRadius: 20,
                    bottomTrailingRadius: 20,
                    topTrailingRadius: 10,
                    style: .continuous
                )
                .fill(Palette.cardElevated)
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 10,
                        bottomLeadingRadius: 20,
                        bottomTrailingRadius: 20,
                        topTrailingRadius: 10,
                        style: .continuous
                    )
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Palette.yellow.opacity(0.35), location: 0.0),
                                .init(color: Color.white.opacity(0.08), location: 0.5),
                                .init(color: Color.white.opacity(0.03), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
            )
            .padding(.horizontal, 6)
            .padding(.top, -6)
            .onAppear {
                syncState(with: draft)
            }
            .onChange(of: draft.id) { _, _ in
                syncState(with: draft)
            }
            .onChange(of: scopedAccounts.map(\.name)) { _, _ in
                if let current = currentDraft {
                    syncAccountSelection(for: current)
                }
            }
            .onChange(of: scopedCategories.map(\.name)) { _, _ in
                if let current = currentDraft {
                    syncCategorySelection(for: current)
                }
            }
        }
    }

    private func dropdownHeader(draft: DraftExpense, count: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(Palette.yellow)
                    .frame(width: 8, height: 8)
                    .shadow(color: Palette.yellow.opacity(0.6), radius: 4)

                Text(count == 1 ? "1 draft expense to review" : "\(count) draft expenses to review")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(formatCurrency(Int(draft.amount.rounded())))
                    .font(.cabin(size: 13, weight: .bold))
                    .foregroundStyle(Palette.yellow)
                    .lineLimit(1)

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("overview.draftReviewDropdownButton")
    }

    private func reviewForm(for draft: DraftExpense) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Parsed Amount & Date row
            HStack(alignment: .firstTextBaseline) {
                Text(formatCurrency(Int(draft.amount.rounded())))
                    .font(.cabin(size: 24, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("overview.draftAmountLabel")

                Spacer()

                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11, weight: .semibold))
                    Text(formatDraftDate(draft.date))
                        .font(.cabin(size: 12, weight: .medium))
                }
                .foregroundStyle(Palette.muted)
            }

            // Editable Name field
            HStack(spacing: 10) {
                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.muted)

                TextField("Name (defaults to \(selectedCategory))", text: $titleText)
                    .font(.cabin(size: 14, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .tint(Palette.accent)
                    .submitLabel(.done)
                    .accessibilityIdentifier("overview.draftTitleField")
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Palette.paper.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Palette.line.opacity(0.55), lineWidth: 1)
            )

            // Category & Account pickers side-by-side
            HStack(spacing: 10) {
                categoryMenu
                if !scopedAccounts.isEmpty {
                    accountMenu
                }
            }

            // Confirm / Discard actions
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                        draftStore.removeDraft(id: draft.id)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Discard")
                            .font(.cabin(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Palette.coral)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Palette.coral.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.biloSpring(scale: 0.96))
                .accessibilityIdentifier("overview.draftDiscardButton")

                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                        _ = draftStore.confirmDraft(
                            draft,
                            title: titleText,
                            categoryName: selectedCategory,
                            accountName: selectedAccount,
                            workspaceId: activeWorkspace?.id,
                            in: modelContext
                        )
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                        Text("Confirm")
                            .font(.cabin(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Palette.accent, in: Capsule())
                }
                .buttonStyle(.biloSpring(scale: 0.96))
                .accessibilityIdentifier("overview.draftConfirmButton")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    private var categoryMenu: some View {
        let currentCat = availableCategories.first(where: { $0.name == selectedCategory })
            ?? availableCategories.first
            ?? ("Food & dining", "fork.knife", Palette.coral)

        return Menu {
            ForEach(availableCategories, id: \.name) { item in
                Button {
                    selectedCategory = item.name
                } label: {
                    Label(item.name, systemImage: item.icon)
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: currentCat.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(currentCat.color)
                Text(currentCat.name)
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(Palette.paper.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Palette.line.opacity(0.55), lineWidth: 1)
            )
        }
        .accessibilityIdentifier("overview.draftCategoryPicker")
    }

    private var accountMenu: some View {
        let tint = accountTint(for: selectedAccount)
        let icon = accountIcon(for: selectedAccount)

        return Menu {
            ForEach(scopedAccounts.map(\.name), id: \.self) { name in
                Button(name) {
                    selectedAccount = name
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(selectedAccount.isEmpty ? "Account" : selectedAccount)
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(Palette.paper.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Palette.line.opacity(0.55), lineWidth: 1)
            )
        }
        .accessibilityIdentifier("overview.draftAccountPicker")
    }

    private func syncState(with draft: DraftExpense) {
        loadedDraftId = draft.id
        titleText = draft.title
        syncCategorySelection(for: draft)
        syncAccountSelection(for: draft)
    }

    private func syncCategorySelection(for draft: DraftExpense) {
        let names = availableCategories.map(\.name)
        if !draft.categoryName.isEmpty,
           let matched = names.first(where: { $0.localizedCaseInsensitiveCompare(draft.categoryName) == .orderedSame }) {
            selectedCategory = matched
        } else if !names.contains(selectedCategory) {
            selectedCategory = names.first ?? "Food & dining"
        }
    }

    private func syncAccountSelection(for draft: DraftExpense) {
        let names = scopedAccounts.map(\.name)
        guard !names.isEmpty else {
            selectedAccount = ""
            return
        }
        if !draft.accountName.isEmpty {
            if let exact = names.first(where: { $0.localizedCaseInsensitiveCompare(draft.accountName) == .orderedSame }) {
                selectedAccount = exact
                return
            }
            if let partial = names.first(where: {
                $0.localizedCaseInsensitiveContains(draft.accountName) ||
                draft.accountName.localizedCaseInsensitiveContains($0)
            }) {
                selectedAccount = partial
                return
            }
        }
        if !names.contains(selectedAccount) {
            selectedAccount = names[0]
        }
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        if let colorName = acc.colorName { return CategoryStyle.color(named: colorName) }
        switch acc.kind {
        case "Cash": return Palette.lime
        case "E-wallet": return Palette.coral
        case "Savings": return Palette.green
        default: return Palette.system
        }
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "creditcard.fill" }
        switch acc.kind {
        case "Cash": return "banknote.fill"
        case "E-wallet": return "wallet.pass.fill"
        case "Savings": return "building.columns.fill"
        default: return "creditcard.fill"
        }
    }

    private func formatCurrency(_ amount: Int) -> String {
        let locale = currencyCode == "IDR" ? Locale(identifier: "id_ID") : .current
        return amount.formatted(.currency(code: currencyCode).locale(locale).precision(.fractionLength(0)))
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
