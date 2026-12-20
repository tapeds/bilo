import SwiftUI
import SwiftData

private struct OverspendPromptPayload: Identifiable {
    var id: String { "\(categoryName)-\(deficitAmount)-\(surplusCategories.count)" }
    let categoryName: String
    let deficitAmount: Int
    let surplusCategories: [(category: FinanceCategory, availableSurplus: Int)]
    let cycleStartDate: Date
}

private enum SplitLinkTab: String, CaseIterable, Hashable {
    case byPerson = "By Person"
    case byExpense = "By Expense"
}

struct AddTransactionSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var savedFinanceCategories: [FinanceCategory]
    @Query(sort: \FinanceAccount.name) private var savedAccounts: [FinanceAccount]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var savedTransactions: [FinanceTransaction]
    @Query(sort: \FinanceExpenseSplit.date, order: .reverse) private var savedSplits: [FinanceExpenseSplit]
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @Environment(\.dismiss) private var dismiss

    var workspaceId: UUID? = nil
    var draft: DraftExpense? = nil

    @State private var showingDetails = false
    @State private var form: TransactionFormModel
    @State private var showingInstallmentFeeEntry = false
    @State private var showingInstallmentMonthlyEntry = false
    @State private var overspendPayload: OverspendPromptPayload? = nil
    @State private var splitDraft = ExpenseSplitDraft()
    @State private var showingSplitSheet = false
    @State private var showingDiscardDraftConfirmation = false
    @State private var selectedSplitTargets: Set<SplitRepaymentSelection> = []
    @State private var showingSplitLinkPicker = false
    @State private var splitLinkTab: SplitLinkTab = .byPerson
    @Namespace private var pickerNamespace

    init(workspaceId: UUID? = nil, draft: DraftExpense? = nil) {
        self.workspaceId = workspaceId
        self.draft = draft
        _showingDetails = State(initialValue: draft != nil)
        _form = State(initialValue: TransactionFormModel(draft: draft))
    }

    private var targetWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveWorkspace(id: workspaceId, from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedFinanceCategories: [FinanceCategory] { savedFinanceCategories.scoped(to: targetWorkspace) }
    private var scopedAccounts: [FinanceAccount] { savedAccounts.scoped(to: targetWorkspace) }
    private var unsettledSplits: [FinanceExpenseSplit] {
        savedSplits.scoped(to: targetWorkspace).filter { !$0.isFullySettled }
    }
    private var unsettledSplitEntries: [(split: FinanceExpenseSplit, participant: SplitParticipant)] {
        unsettledSplits.flatMap { split in
            split.participants
                .filter { !$0.isSettled }
                .map { (split: split, participant: $0) }
        }
    }
    private var canLinkDraftToSplit: Bool {
        draft != nil && form.type == .income && !unsettledSplits.isEmpty
    }
    private var selectedUnsettledEntries: [(split: FinanceExpenseSplit, participant: SplitParticipant)] {
        unsettledSplitEntries.filter { entry in
            selectedSplitTargets.contains(
                SplitRepaymentSelection(splitId: entry.split.id, participantId: entry.participant.id)
            )
        }
    }
    private var isLinkedToSplit: Bool {
        canLinkDraftToSplit && !selectedUnsettledEntries.isEmpty
    }
    private var selectedSplitOwedTotal: Double {
        selectedUnsettledEntries.reduce(0.0) { $0 + $1.participant.remainingAmount }
    }
    private var selectedUniqueSplitCount: Int {
        Set(selectedUnsettledEntries.map { $0.split.id }).count
    }
    private var splitLinkPeople: [SplitPersonSummary] {
        ExpenseSplitCalculator.personSummaries(from: unsettledSplits).filter { $0.totalOwed >= 0.5 }
    }

    private var categories: [(name: String, icon: String, color: Color)] {
        if form.type == .income {
            return CategoryStyle.fallbackIncomeCategories
        }
        if scopedFinanceCategories.isEmpty { return CategoryStyle.fallbackExpenseCategories }
        return scopedFinanceCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    private var currencyCode: String {
        WorkspaceManager.resolvedCurrency(workspace: targetWorkspace, preferences: preferences.first)
    }
    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        return CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "wallet.pass.fill" }
        return CategoryStyle.accountIcon(forKind: acc.kind)
    }

    private var selectedAccountModel: FinanceAccount? {
        scopedAccounts.first(where: { $0.name == form.accountName })
    }

    private var isSelectedAccountCredit: Bool {
        form.type == .expense && (selectedAccountModel?.isCreditAccount ?? false)
    }

    var body: some View {
        ZStack {
            if showingDetails {
                detailsStep
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)
                            )
                    )
            } else {
                amountStep
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: .leading).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            )
                    )
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .sheet(item: $overspendPayload) { payload in
            CoverOverspendSheet(
                categoryName: payload.categoryName,
                deficitAmount: payload.deficitAmount,
                currencyCode: currencyCode,
                surplusCategories: payload.surplusCategories,
                onCover: { shiftsToApply in
                    let mappedShifts = shiftsToApply.map { (fromCategoryName: $0.category.name, amount: $0.amount) }
                    commitSave(overspendShifts: mappedShifts, cycleStartDate: payload.cycleStartDate)
                },
                onSaveWithoutCovering: {
                    commitSave()
                },
                onCancel: {
                }
            )
            .presentationDetents([.large])
            .presentationBackground(Palette.paper)
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showingSplitSheet) {
            SplitEditorSheet(
                draft: $splitDraft,
                transactionTotal: Binding(
                    get: { form.principalAmountValue },
                    set: { form.amountText = MoneyFormatter.formatEditableAmount($0) }
                ),
                transactionTitle: form.resolvedTitleForSave,
                transactionDate: form.date,
                currencyCode: currencyCode,
                workspaceId: targetWorkspace?.id
            )
        }
        .sheet(isPresented: $showingInstallmentFeeEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: { form.installmentFeeText },
                    set: { form.updateInstallmentFee($0) }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
            )
        }
        .sheet(isPresented: $showingInstallmentMonthlyEntry) {
            BalanceEntrySheet(
                balanceText: Binding(
                    get: {
                        form.installmentMonthlyOverrideText.isEmpty
                            ? String(form.resolvedInstallmentTotals(isCreditAccount: isSelectedAccountCredit).monthly.roundedInt)
                            : form.installmentMonthlyOverrideText
                    },
                    set: { form.updateInstallmentMonthlyOverride($0) }
                ),
                currencySymbol: currencySymbol,
                currencyCode: currencyCode
            )
        }
        .onAppear {
            form.syncAccounts(
                availableNames: scopedAccounts.map(\.name),
                fallbackHint: draft?.notificationSource,
                preferredAccountName: preferredLastUsedAccountName
            )
            form.syncInitialCategory(availableExpenseCategoryNames: scopedFinanceCategories.map(\.name), draft: draft)
        }
        .onChange(of: scopedAccounts.map(\.name)) { _, names in
            form.syncAccounts(
                availableNames: names,
                fallbackHint: draft?.notificationSource,
                preferredAccountName: preferredLastUsedAccountName
            )
        }
        .onChange(of: form.accountName) { _, newAccount in
            form.selectAccount(newAccount, availableNames: scopedAccounts.map(\.name))
        }
    }

    private var amountStep: some View {
        VStack(spacing: 0) {
            HStack {
                if draft != nil {
                    roundButton("chevron.left", label: "Back") { showingDetails = true }
                } else {
                    roundButton("xmark", label: "Cancel") { dismiss() }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            transactionTypePicker
                .padding(.horizontal, 16)
                .padding(.top, 10)

            accountSelectorPill
                .padding(.top, 16)

            Spacer(minLength: 14)

            Text("\(currencySymbol) \(formattedAmount)")
                .font(.cabin(size: 55, weight: .semibold))
                .monospacedDigit()
                .tracking(-1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, minHeight: 68)
                .contentTransition(.numericText())
                .padding(.horizontal, 16)
                .accessibilityLabel("Amount: \(formattedAmount) \(currencyCode)")

            Spacer(minLength: 14)

            let keypadAllowsDecimal = NumericKeypadAuxiliaryKey.forCurrency(currencyCode, allowsDecimal: true) == .decimal
            NumericKeypad(currencyCode: currencyCode, allowsDecimal: true) { key in
                withAnimation(.biloSelection) {
                    form.amountText = NumericKeypad.applyKey(
                        key,
                        to: form.amountText,
                        allowsDecimal: keypadAllowsDecimal,
                        maxDigits: 12
                    )
                }
            }
            .padding(.horizontal, 16)

            Button {
                withAnimation(.biloStep) {
                    showingDetails = true
                }
            } label: {
                Text("Next")
                    .font(.cabin(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Palette.system, in: Capsule())
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .disabled(!form.isAmountValid)
            .opacity(form.isAmountValid ? 1.0 : 0.45)
            .animation(.biloSelection, value: form.isAmountValid)
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 20)
        }
    }

    private var transactionTypePicker: some View {
        SegmentedPillPicker(
            options: TransactionType.editableTypes,
            selection: form.type,
            namespace: pickerNamespace,
            pillId: "addTxTypePill",
            label: { $0.rawValue },
            icon: { $0.icon },
            activeTint: { opt in
                switch opt {
                case .income: return Palette.green
                case .transfer: return Color(red: 0.40, green: 0.72, blue: 0.90)
                default: return Palette.coral
                }
            },
            onSelect: { opt in
                form.selectType(opt, fallbackExpenseCategory: scopedFinanceCategories.first?.name)
                if opt != .income {
                    selectedSplitTargets.removeAll()
                    showingSplitLinkPicker = false
                }
            }
        )
    }

    @ViewBuilder
    private var accountSelectorPill: some View {
        if !scopedAccounts.isEmpty {
            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { value in
                    Button(value) { form.selectAccount(value, availableNames: scopedAccounts.map(\.name)) }
                }
            } label: {
                let tint = accountTint(for: form.accountName)
                HStack(spacing: 8) {
                    Image(systemName: accountIcon(for: form.accountName))
                        .foregroundStyle(tint)
                    Text(accountPillLabel)
                        .foregroundStyle(Palette.ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .font(.cabin(size: 16, weight: .medium))
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(tint.opacity(0.12), in: Capsule())
                .overlay(Capsule().stroke(tint.opacity(0.4), lineWidth: 1))
            }
            .accessibilityIdentifier("transaction.accountPicker")
        }
    }

    private var accountPillLabel: String {
        switch form.type {
        case .income: "Deposit into: \(form.accountName)"
        case .transfer: "From: \(form.accountName)"
        default: form.accountName
        }
    }

    private var detailsStep: some View {
        VStack(spacing: 0) {
            HStack {
                roundButton("chevron.left", label: "Back") {
                    if draft != nil {
                        dismiss()
                    } else {
                        withAnimation(.biloStep) {
                            showingDetails = false
                        }
                    }
                }
                Spacer()
                if let draft {
                    Button {
                        showingDiscardDraftConfirmation = true
                    } label: {
                        Image(systemName: "trash").font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Palette.coral)
                            .frame(width: 44, height: 44)
                            .biloCard(cornerRadius: 22)
                    }
                    .buttonStyle(.biloSpring(scale: 0.92))
                    .accessibilityLabel("Discard draft")
                    .confirmationDialog("Discard this draft?", isPresented: $showingDiscardDraftConfirmation, titleVisibility: .visible) {
                        Button("Discard draft", role: .destructive) {
                            withAnimation(.biloData) {
                                DraftExpenseStore.shared.removeDraft(id: draft.id)
                            }
                            dismiss()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This draft will be permanently removed from your review queue.")
                    }
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 16).padding(.top, 14)

            Button {
                withAnimation(.biloStep) {
                    showingDetails = false
                }
            } label: {
                Text("\(currencySymbol) \(formattedAmount)")
                    .font(.cabin(size: 35, weight: .semibold))
                    .monospacedDigit()
                    .tracking(-0.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .allowsTightening(true)
                    .padding(.horizontal, 16)
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .padding(.top, 20).padding(.bottom, 17)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if form.type == .transfer {
                        transferAccountsCard
                        dateField
                    } else if form.type == .income {
                        if canLinkDraftToSplit {
                            draftSplitLinkSection
                        }
                        if !isLinkedToSplit {
                            categoryPicker
                            labeledField("From where", icon: "arrow.down.left.circle", placeholder: "e.g. Salary, Client, Freelance", text: $form.title)
                        }
                        depositAccountCard
                        dateField
                    } else {
                        categoryPicker
                        labeledField("Title", icon: "building.2", placeholder: "Optional", text: $form.title)
                        dateField
                        if isSelectedAccountCredit {
                            InstallmentPlanSection(
                                form: $form,
                                isCreditAccount: isSelectedAccountCredit,
                                currencyCode: currencyCode,
                                currencySymbol: currencySymbol,
                                namespace: pickerNamespace,
                                pillId: "addTxInstallmentPill",
                                onTapMonthly: { showingInstallmentMonthlyEntry = true },
                                onTapFee: { showingInstallmentFeeEntry = true }
                            )
                        }
                        splitField
                        if !isSelectedAccountCredit {
                            recurringField
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .biloScrollEdgeFade()

            let canSave = form.isAmountValid
                && (form.type != .transfer || !form.targetAccountName.isEmpty)
                && (!isLinkedToSplit || !form.accountName.isEmpty)
            Button { saveTransaction() } label: {
                Text("Save").font(.cabin(size: 18, weight: .semibold)).foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Palette.system, in: Capsule())
            }
            .buttonStyle(.biloSpring(scale: 0.96))
            .disabled(!canSave)
            .opacity(canSave ? 1.0 : 0.45)
            .animation(.biloSelection, value: canSave)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 18)
            .background(Palette.paper)
        }
    }

    private var draftSplitLinkSection: some View {
        let headerTitle: String = {
            guard isLinkedToSplit else { return "Link to split" }
            let uniqueNames = Set(selectedUnsettledEntries.map { $0.participant.name.lowercased() })
            let splitLabel = "\(selectedUniqueSplitCount) \(selectedUniqueSplitCount == 1 ? "split" : "splits")"
            if uniqueNames.count == 1, let singleName = selectedUnsettledEntries.first?.participant.name {
                return "\(singleName) · \(splitLabel)"
            }
            return splitLabel
        }()

        return VStack(alignment: .leading, spacing: 6) {
            Text("Settle split")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.biloStep) {
                            showingSplitLinkPicker.toggle()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(isLinkedToSplit ? Palette.yellow : Palette.muted)
                                .frame(width: 22)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(headerTitle)
                                    .font(.cabin(size: 15, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                if isLinkedToSplit {
                                    Text("\(MoneyFormatter.formatCurrency(selectedSplitOwedTotal, code: currencyCode)) owed")
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Palette.yellow)
                                        .lineLimit(1)
                                }
                            }

                            Spacer(minLength: 6)

                            if !isLinkedToSplit {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                    .rotationEffect(.degrees(showingSplitLinkPicker ? 180 : 0))
                            }
                        }
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isLinkedToSplit {
                        Button("Clear") {
                            withAnimation(.biloSelection) {
                                selectedSplitTargets.removeAll()
                            }
                        }
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.biloStep) {
                                showingSplitLinkPicker.toggle()
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                                .rotationEffect(.degrees(showingSplitLinkPicker ? 180 : 0))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)

                if showingSplitLinkPicker {
                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 1)

                    SegmentedPillPicker(
                        options: SplitLinkTab.allCases,
                        selection: splitLinkTab,
                        namespace: pickerNamespace,
                        pillId: "draftSplitLinkTab",
                        height: 32,
                        label: { $0.rawValue },
                        activeTint: { _ in Palette.accent },
                        onSelect: { splitLinkTab = $0 }
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)

                    Rectangle()
                        .fill(Palette.hairline)
                        .frame(height: 1)

                    if splitLinkTab == .byPerson {
                        ForEach(Array(splitLinkPeople.enumerated()), id: \.element.id) { index, person in
                            if index > 0 {
                                Rectangle()
                                    .fill(Palette.hairline)
                                    .frame(height: 1)
                                    .padding(.horizontal, 14)
                            }
                            splitPersonRow(person)
                        }
                    } else {
                        ForEach(Array(unsettledSplitEntries.enumerated()), id: \.offset) { index, entry in
                            if index > 0 {
                                Rectangle()
                                    .fill(Palette.hairline)
                                    .frame(height: 1)
                                    .padding(.horizontal, 14)
                            }
                            splitExpenseRow(split: entry.split, participant: entry.participant)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .biloCard(cornerRadius: 14)
        }
    }

    private func splitPersonRow(_ person: SplitPersonSummary) -> some View {
        let personTargets = selections(for: person.name)
        let isSelected = !personTargets.isEmpty && personTargets.isSubset(of: selectedSplitTargets)

        return Button {
            withAnimation(.biloSelection) {
                if isSelected {
                    selectedSplitTargets.subtract(personTargets)
                } else {
                    selectedSplitTargets.formUnion(personTargets)
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? Palette.accent : Palette.muted.opacity(0.45))

                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name)
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text("\(person.unsettledCount) open \(person.unsettledCount == 1 ? "split" : "splits")")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(MoneyFormatter.formatCurrency(person.totalOwed, code: currencyCode))
                    .font(.cabin(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.yellow)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
    }

    private func splitExpenseRow(split: FinanceExpenseSplit, participant: SplitParticipant) -> some View {
        let target = SplitRepaymentSelection(splitId: split.id, participantId: participant.id)
        let isSelected = selectedSplitTargets.contains(target)

        return Button {
            withAnimation(.biloSelection) {
                if isSelected {
                    selectedSplitTargets.remove(target)
                } else {
                    selectedSplitTargets.insert(target)
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? Palette.accent : Palette.muted.opacity(0.45))

                VStack(alignment: .leading, spacing: 2) {
                    Text(participant.name)
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Text("\(split.transactionTitle) · \(split.date.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(MoneyFormatter.formatCurrency(participant.remainingAmount, code: currencyCode))
                    .font(.cabin(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.yellow)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
    }

    private func selections(for personName: String) -> Set<SplitRepaymentSelection> {
        Set(
            unsettledSplitEntries
                .filter { $0.participant.name.localizedCaseInsensitiveCompare(personName) == .orderedSame }
                .map { SplitRepaymentSelection(splitId: $0.split.id, participantId: $0.participant.id) }
        )
    }

    private var depositAccountCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Deposit into")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Menu {
                ForEach(scopedAccounts.map(\.name), id: \.self) { value in
                    Button(value) { form.selectAccount(value, availableNames: scopedAccounts.map(\.name)) }
                }
            } label: {
                let tint = accountTint(for: form.accountName)
                HStack(spacing: 10) {
                    Image(systemName: accountIcon(for: form.accountName))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(form.accountName.isEmpty ? "Select account" : form.accountName)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .biloCard(cornerRadius: 14)
            }
        }
    }

    private var transferAccountsCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("From account")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.map(\.name), id: \.self) { acc in
                        Button(acc) {
                            form.selectAccount(acc, availableNames: scopedAccounts.map(\.name))
                        }
                    }
                } label: {
                    let tint = accountTint(for: form.accountName)
                    HStack(spacing: 10) {
                        Image(systemName: accountIcon(for: form.accountName))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(form.accountName.isEmpty ? "Select account" : form.accountName)
                            .font(.cabin(size: 15, weight: .medium))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .biloCard(cornerRadius: 14)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("To account")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Menu {
                    ForEach(scopedAccounts.filter { $0.name != form.accountName }.map(\.name), id: \.self) { acc in
                        Button(acc) { form.targetAccountName = acc }
                    }
                } label: {
                    let tint = form.targetAccountName.isEmpty ? Palette.muted : accountTint(for: form.targetAccountName)
                    HStack(spacing: 10) {
                        Image(systemName: form.targetAccountName.isEmpty ? "creditcard.fill" : accountIcon(for: form.targetAccountName))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                        Text(form.targetAccountName.isEmpty ? "Select destination" : form.targetAccountName)
                            .font(.cabin(size: 15, weight: .medium))
                            .foregroundStyle(form.targetAccountName.isEmpty ? Palette.muted : Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .biloCard(cornerRadius: 14)
                }
                if scopedAccounts.count < 2 {
                    Text("Add a second account to record a transfer.")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 2)
                }
            }
        }
    }

    private var dateField: some View {
        DatePickerCard(label: "Date", date: $form.date, displayedComponents: [.date, .hourAndMinute])
    }

    private var splitField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Split expense")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            SplitSummaryRow(
                draft: splitDraft,
                transactionTotal: form.principalAmountValue,
                currencyCode: currencyCode,
                action: { showingSplitSheet = true }
            )
        }
    }

    private var recurringField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recurring")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            SegmentedPillPicker(
                options: RecurringFrequency.allCases,
                selection: form.recurringFrequency,
                namespace: pickerNamespace,
                pillId: "addTxRecurringPill",
                label: { $0.rawValue },
                activeTint: { _ in Palette.accent },
                onSelect: { form.toggleRecurringFrequency($0) }
            )
        }
    }

    private var categoryPicker: some View {
        CategoryPickerStrip(label: "Select category", items: categories, selectedName: $form.categoryName)
    }

    private func saveTransaction() {
        guard form.isAmountValid else { return }

        if isLinkedToSplit {
            let ledger = FinanceLedger(modelContext: modelContext)
            ledger.recordSelectedSplitRepayments(
                selections: selectedSplitTargets,
                splits: unsettledSplits,
                amount: form.principalAmountValue,
                receivingAccountName: form.accountName,
                date: form.date,
                accounts: scopedAccounts,
                draftId: draft?.id
            )
            saveLastUsedAccountName(form.accountName)
            dismiss()
            return
        }

        if form.type == .expense {
            let ledger = FinanceLedger(modelContext: modelContext)
            if let evaluation = ledger.evaluateOverspend(
                categoryName: form.resolvedCategoryForSave,
                amount: form.principalAmountValue,
                date: form.date,
                isCreditAccount: isSelectedAccountCredit,
                splitDraft: splitDraft,
                workspace: targetWorkspace,
                preferences: preferences.first
            ) {
                overspendPayload = OverspendPromptPayload(
                    categoryName: evaluation.categoryName,
                    deficitAmount: evaluation.deficitAmount,
                    surplusCategories: evaluation.surplusCategories,
                    cycleStartDate: evaluation.cycleStartDate
                )
                return
            }
        }

        commitSave()
    }

    private func commitSave(
        overspendShifts: [(fromCategoryName: String, amount: Int)] = [],
        cycleStartDate: Date? = nil
    ) {
        guard let txDraft = form.makeTransactionDraft(
            isCreditAccount: isSelectedAccountCredit,
            workspaceId: targetWorkspace?.id
        ) else { return }

        let ledger = FinanceLedger(modelContext: modelContext)
        ledger.recordTransaction(
            txDraft,
            splitDraft: splitDraft,
            recurringFrequency: form.recurringFrequency?.rawValue,
            overspendShifts: overspendShifts,
            cycleStartDate: cycleStartDate,
            draftId: draft?.id
        )
        saveLastUsedAccountName(txDraft.accountName)
        dismiss()
    }

    private var lastUsedAccountStorageKey: String {
        "lastUsedAccountName.\(targetWorkspace?.id.uuidString ?? "default")"
    }

    private var preferredLastUsedAccountName: String? {
        if let saved = UserDefaults.standard.string(forKey: lastUsedAccountStorageKey), !saved.isEmpty {
            return saved
        }
        return savedTransactions
            .scoped(to: targetWorkspace)
            .first(where: { $0.isRegularExpense || $0.isRegularIncome || $0.transactionType == .transfer })?
            .accountName
    }

    private func saveLastUsedAccountName(_ accountName: String) {
        let trimmed = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UserDefaults.standard.set(trimmed, forKey: lastUsedAccountStorageKey)
    }

    private var formattedAmount: String {
        MoneyFormatter.formatAmountInput(form.amountText, code: currencyCode)
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        RoundIconButton(symbol: symbol, label: label, action: action)
    }

    private func labeledField(_ title: String, icon: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
                TextField(placeholder, text: text)
                    .font(.cabin(size: 15, weight: .medium))
                    .tint(Palette.accent)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .biloCard(cornerRadius: 14)
        }
    }
}

#Preview("Income Draft — Link Split") {
    let schema = FinanceSchema.schema
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: schema, configurations: [config])
    let context = container.mainContext

    context.insert(FinancePreferences(cycleStartDay: 1, currencyCode: "IDR"))
    context.insert(FinanceAccount(name: "BCA", kind: "Bank", balance: 2_500_000))
    context.insert(FinanceAccount(name: "GoPay", kind: "E-Wallet", balance: 350_000))

    let coffeeSplit = FinanceExpenseSplit(
        transactionTitle: "Coffee Run",
        totalAmount: 100_000,
        myShare: 50_000,
        date: Calendar.current.date(byAdding: .day, value: -3, to: .now) ?? .now,
        accountName: "BCA",
        categoryName: "Food & dining",
        participants: [SplitParticipant(name: "Alice", computedAmount: 50_000)]
    )
    let dinnerSplit = FinanceExpenseSplit(
        transactionTitle: "Ramen Dinner",
        totalAmount: 240_000,
        myShare: 90_000,
        date: Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now,
        accountName: "BCA",
        categoryName: "Food & dining",
        participants: [
            SplitParticipant(name: "Alice", computedAmount: 75_000),
            SplitParticipant(name: "Bob", computedAmount: 75_000)
        ]
    )
    context.insert(coffeeSplit)
    context.insert(dinnerSplit)

    let draft = DraftExpense(
        amount: 125_000,
        type: "Income",
        accountName: "BCA",
        date: .now
    )

    return AddTransactionSheet(draft: draft)
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
