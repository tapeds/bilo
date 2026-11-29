import SwiftUI
import SwiftData
import UIKit

struct SplitEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var savedSplits: [FinanceExpenseSplit]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    @Binding var draft: ExpenseSplitDraft
    @Binding var transactionTotal: Double
    let transactionTitle: String
    let transactionDate: Date
    let currencyCode: String
    var workspaceId: UUID? = nil

    @State private var localDraft: ExpenseSplitDraft = ExpenseSplitDraft()
    @State private var newPersonName: String = ""
    @State private var newItemName: String = ""
    @State private var newItemPriceText: String = ""
    @State private var newItemAssignedToMe: Bool = true
    @State private var newItemAssigneeIds: Set<UUID> = []
    @State private var editingPinTarget: PinTarget? = nil
    @State private var pinAmountText: String = ""
    @State private var taxText: String = ""
    @State private var serviceText: String = ""
    @State private var discountText: String = ""
    @State private var copiedBreakdown: Bool = false
    @Namespace private var modeNamespace

    private enum PinTarget: Identifiable, Equatable {
        case me
        case participant(UUID, String)

        var id: String {
            switch self {
            case .me: return "me"
            case .participant(let id, _): return id.uuidString
            }
        }

        var displayName: String {
            switch self {
            case .me: return "Me"
            case .participant(_, let name): return name
            }
        }
    }

    private var targetWorkspace: FinanceWorkspace? {
        if let workspaceId {
            return workspaces.first { $0.id == workspaceId }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedSplits: [FinanceExpenseSplit] {
        savedSplits.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var recentPeople: [String] {
        ExpenseSplitService.recentPeopleNames(from: scopedSplits)
    }

    private var currencySymbol: String {
        TodayWidgetFormatter.currencySymbol(for: currencyCode)
    }

    private var calculation: SplitCalculationResult {
        ExpenseSplitCalculator.calculate(draft: localDraft, transactionTotal: effectiveTotalForCalculation)
    }

    private var effectiveTotalForCalculation: Double {
        if localDraft.mode == .itemized {
            return ExpenseSplitCalculator.calculateItemized(
                items: localDraft.items,
                participants: localDraft.participants,
                taxMode: localDraft.taxMode,
                taxValue: localDraft.taxValue,
                serviceMode: localDraft.serviceMode,
                serviceValue: localDraft.serviceValue,
                discountMode: localDraft.discountMode,
                discountValue: localDraft.discountValue
            ).totalAmount
        }
        return transactionTotal
    }

    private var breakdownShareText: String {
        ExpenseSplitCalculator.formatBreakdownText(
            title: transactionTitle,
            date: transactionDate,
            currencyCode: currencyCode,
            draft: localDraft,
            transactionTotal: effectiveTotalForCalculation
        )
    }

    private func formatMoney(_ value: Double) -> String {
        TodayWidgetFormatter.formatCurrency(Int(value.rounded()), code: currencyCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    modePicker
                    peopleSection

                    if localDraft.mode == .equalCustom {
                        equalCustomSection
                    } else {
                        itemizedSection
                    }

                    summaryCard

                    if localDraft.isActive {
                        actionButtonsRow
                    }
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Split Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { applyAndDismiss() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(canSave ? Palette.accent : Palette.muted)
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
        .onAppear {
            localDraft = draft
            taxText = localDraft.taxValue > 0 ? formatNumberInput(localDraft.taxValue) : ""
            serviceText = localDraft.serviceValue > 0 ? formatNumberInput(localDraft.serviceValue) : ""
            discountText = localDraft.discountValue > 0 ? formatNumberInput(localDraft.discountValue) : ""
        }
        .sheet(item: $editingPinTarget) { target in
            pinAmountSheet(for: target)
        }
    }

    private var canSave: Bool {
        if !localDraft.isActive { return true } // Allows clearing the split
        if localDraft.mode == .equalCustom {
            return !calculation.isOverAllocated
        }
        return calculation.unassignedItemCount == 0 && calculation.totalAmount > 0
    }

    // MARK: - Mode Picker

    private var modePicker: some View {
        HStack(spacing: 6) {
            ForEach(SplitMode.allCases, id: \.self) { mode in
                let isSelected = localDraft.mode == mode
                Button {
                    withAnimation(.biloSelection) {
                        localDraft.mode = mode
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .equalCustom ? "equal.circle.fill" : "list.bullet.rectangle.portrait.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(mode.label)
                            .font(.cabin(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(Palette.accent.opacity(0.20))
                                    .overlay(Capsule().stroke(Palette.accent.opacity(0.65), lineWidth: 1.2))
                                    .matchedGeometryEffect(id: "splitModePill", in: modeNamespace)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(Palette.card, in: Capsule())
        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
    }

    // MARK: - People Section

    private var peopleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("People in this split")
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    TextField("Add person name", text: $newPersonName)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .tint(Palette.accent)
                        .submitLabel(.done)
                        .onSubmit { addNewPerson() }
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .biloCard(cornerRadius: 14)

                Button {
                    addNewPerson()
                } label: {
                    Text("Add")
                        .font(.cabin(size: 14, weight: .bold))
                        .foregroundStyle(Palette.paper)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(
                            newPersonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Palette.muted.opacity(0.4)
                                : Palette.accent,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
                .disabled(newPersonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .buttonStyle(.biloSpring(scale: 0.95))
            }

            if !recentPeople.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(recentPeople, id: \.self) { name in
                            let isAdded = localDraft.participants.contains {
                                $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
                            }
                            Button {
                                toggleRecentPerson(name)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: isAdded ? "checkmark.circle.fill" : "plus.circle")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(name)
                                        .font(.cabin(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(isAdded ? Palette.accent : Palette.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    isAdded ? Palette.accent.opacity(0.16) : Palette.card,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(
                                        isAdded ? Palette.accent.opacity(0.6) : Palette.line.opacity(0.6),
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(.biloSpring(scale: 0.94))
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: - Equal / Custom Section

    private var equalCustomSection: some View {
        let calc = calculation
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Shares")
                    .font(.cabin(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                Spacer()
                Button {
                    withAnimation(.biloSelection) {
                        localDraft.includeMe.toggle()
                        if !localDraft.includeMe {
                            localDraft.myPinnedAmount = nil
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: localDraft.includeMe ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Include me")
                            .font(.cabin(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(localDraft.includeMe ? Palette.accent : Palette.muted)
                }
                .buttonStyle(.plain)
            }

            if localDraft.participants.isEmpty {
                EmptyStateCard(icon: "person.2", message: "Add at least one person above to split this expense.")
            } else {
                Text("Tap any amount to pin a custom value — everyone else splits the rest equally.")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)

                VStack(spacing: 8) {
                    if localDraft.includeMe {
                        equalParticipantRow(
                            name: "Me (You)",
                            isMe: true,
                            isPinned: localDraft.myPinnedAmount != nil,
                            amount: calc.myShare,
                            onTapAmount: {
                                pinAmountText = formatNumberInput(localDraft.myPinnedAmount ?? calc.myShare)
                                editingPinTarget = .me
                            },
                            onUnpin: {
                                withAnimation(.biloSelection) {
                                    localDraft.myPinnedAmount = nil
                                }
                            },
                            onRemove: nil
                        )
                    }

                    ForEach(calc.participants) { participant in
                        equalParticipantRow(
                            name: participant.name,
                            isMe: false,
                            isPinned: participant.isPinned,
                            amount: participant.computedAmount,
                            onTapAmount: {
                                pinAmountText = formatNumberInput(participant.pinnedAmount ?? participant.computedAmount)
                                editingPinTarget = .participant(participant.id, participant.name)
                            },
                            onUnpin: {
                                withAnimation(.biloSelection) {
                                    if let idx = localDraft.participants.firstIndex(where: { $0.id == participant.id }) {
                                        localDraft.participants[idx].isPinned = false
                                        localDraft.participants[idx].pinnedAmount = nil
                                    }
                                }
                            },
                            onRemove: {
                                removeParticipant(id: participant.id)
                            }
                        )
                    }
                }

                if calc.isOverAllocated {
                    warningBanner(
                        icon: "exclamationmark.triangle.fill",
                        text: "Custom amounts exceed total by \(formatMoney(calc.overflowAmount)). Lower a pinned amount or unpin someone.",
                        color: Palette.coral
                    )
                } else if calc.unassignedRemainder > 0.5 {
                    warningBanner(
                        icon: "info.circle.fill",
                        text: "\(formatMoney(calc.unassignedRemainder)) left unassigned since everyone is pinned.",
                        color: Palette.yellow
                    )
                }
            }
        }
    }

    private func equalParticipantRow(
        name: String,
        isMe: Bool,
        isPinned: Bool,
        amount: Double,
        onTapAmount: @escaping () -> Void,
        onUnpin: @escaping () -> Void,
        onRemove: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill((isMe ? Palette.accent : Palette.yellow).opacity(0.18))
                .frame(width: 34, height: 34)
                .overlay(
                    Text(String(name.prefix(1)).uppercased())
                        .font(.cabin(size: 14, weight: .bold))
                        .foregroundStyle(isMe ? Palette.accent : Palette.yellow)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text(isPinned ? "Custom (pinned)" : "Auto equal")
                    .font(.cabin(size: 11, weight: .medium))
                    .foregroundStyle(isPinned ? Palette.yellow : Palette.muted)
            }

            Spacer()

            if isPinned {
                Button {
                    onUnpin()
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset to equal split")
            }

            Button {
                onTapAmount()
            } label: {
                HStack(spacing: 4) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(formatMoney(amount))
                        .font(.cabin(size: 14, weight: .bold))
                        .contentTransition(.numericText())
                }
                .foregroundStyle(isPinned ? Palette.yellow : Palette.ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    (isPinned ? Palette.yellow.opacity(0.14) : Palette.line.opacity(0.55)),
                    in: Capsule()
                )
            }
            .buttonStyle(.biloSpring(scale: 0.94))

            if let onRemove {
                Button {
                    onRemove()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(name)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .biloCard(cornerRadius: 16)
    }

    // MARK: - Itemized Section

    private var itemizedSection: some View {
        let calc = calculation
        return VStack(alignment: .leading, spacing: 14) {
            if localDraft.participants.isEmpty {
                EmptyStateCard(icon: "person.2", message: "Add at least one person above before assigning items.")
            } else {
                // Add Item Composer
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add item")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)

                    HStack(spacing: 8) {
                        TextField("Item (e.g. Ramen)", text: $newItemName)
                            .font(.cabin(size: 14, weight: .medium))
                            .foregroundStyle(Palette.ink)
                            .tint(Palette.accent)
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(Palette.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        HStack(spacing: 4) {
                            Text(currencySymbol)
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            TextField("Price", text: $newItemPriceText)
                                .keyboardType(.decimalPad)
                                .font(.cabin(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .tint(Palette.accent)
                        }
                        .padding(.horizontal, 10)
                        .frame(width: 120, height: 42)
                        .background(Palette.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // Assignee selector pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            assigneeChip(label: "Me", selected: newItemAssignedToMe, tint: Palette.accent) {
                                newItemAssignedToMe.toggle()
                            }
                            ForEach(localDraft.participants) { p in
                                let isSelected = newItemAssigneeIds.contains(p.id)
                                assigneeChip(label: p.name, selected: isSelected, tint: Palette.yellow) {
                                    if isSelected {
                                        newItemAssigneeIds.remove(p.id)
                                    } else {
                                        newItemAssigneeIds.insert(p.id)
                                    }
                                }
                            }
                        }
                    }

                    let parsedPrice = parseDouble(newItemPriceText)
                    let hasAssignees = newItemAssignedToMe || !newItemAssigneeIds.isEmpty
                    Button {
                        addNewItem()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add item")
                        }
                        .font(.cabin(size: 14, weight: .bold))
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(
                            (parsedPrice > 0 && hasAssignees) ? Palette.accent : Palette.muted.opacity(0.35),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    }
                    .disabled(parsedPrice <= 0 || !hasAssignees)
                    .buttonStyle(.biloSpring(scale: 0.96))
                }
                .padding(14)
                .biloCard(cornerRadius: 18)

                // Items List
                if !localDraft.items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Items (\(localDraft.items.count))")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        ForEach(localDraft.items) { item in
                            itemRow(item)
                        }
                    }
                }

                // Tax / Service / Discount
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tax, Service & Discount (split proportionally)")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)

                    feeRow(
                        title: "Tax",
                        text: $taxText,
                        mode: Binding(
                            get: { localDraft.taxMode },
                            set: { localDraft.taxMode = $0 }
                        ),
                        computedAmount: calc.taxAmount
                    ) { val in
                        localDraft.taxValue = val
                    }

                    feeRow(
                        title: "Service",
                        text: $serviceText,
                        mode: Binding(
                            get: { localDraft.serviceMode },
                            set: { localDraft.serviceMode = $0 }
                        ),
                        computedAmount: calc.serviceAmount
                    ) { val in
                        localDraft.serviceValue = val
                    }

                    feeRow(
                        title: "Discount",
                        text: $discountText,
                        mode: Binding(
                            get: { localDraft.discountMode },
                            set: { localDraft.discountMode = $0 }
                        ),
                        computedAmount: -calc.discountAmount
                    ) { val in
                        localDraft.discountValue = val
                    }
                }
                .padding(14)
                .biloCard(cornerRadius: 18)

                // Per-person itemized breakdown
                VStack(alignment: .leading, spacing: 8) {
                    Text("Calculated totals")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.muted)

                    itemizedPersonRow(name: "Me (You)", subtotal: calc.mySubtotal, total: calc.myShare, isMe: true)
                    ForEach(calc.participants) { p in
                        itemizedPersonRow(
                            name: p.name,
                            subtotal: calc.participantSubtotals[p.id] ?? 0,
                            total: p.computedAmount,
                            isMe: false
                        )
                    }
                }

                if calc.unassignedItemCount > 0 {
                    warningBanner(
                        icon: "exclamationmark.triangle.fill",
                        text: "\(calc.unassignedItemCount) item(s) have no person assigned.",
                        color: Palette.coral
                    )
                }

                if abs(calc.totalAmount - transactionTotal) > 0.5 && calc.totalAmount > 0 {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundStyle(Palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Itemized total: \(formatMoney(calc.totalAmount))")
                                .font(.cabin(size: 13, weight: .bold))
                                .foregroundStyle(Palette.ink)
                            Text("Transaction total will update to match when you tap Done.")
                                .font(.cabin(size: 11, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.accent.opacity(0.35), lineWidth: 1))
                }
            }
        }
    }

    private func assigneeChip(label: String, selected: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(selected ? tint : Palette.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(selected ? tint.opacity(0.18) : Palette.paper.opacity(0.55), in: Capsule())
                .overlay(Capsule().stroke(selected ? tint.opacity(0.6) : Palette.line.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func itemRow(_ item: SplitLineItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.name.isEmpty ? "Item" : item.name)
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(formatMoney(item.price))
                    .font(.cabin(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                Button {
                    withAnimation(.biloSelection) {
                        localDraft.items.removeAll { $0.id == item.id }
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.coral.opacity(0.85))
                        .padding(.leading, 6)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    assigneeChip(label: "Me", selected: item.assignedToMe, tint: Palette.accent) {
                        if let idx = localDraft.items.firstIndex(where: { $0.id == item.id }) {
                            localDraft.items[idx].assignedToMe.toggle()
                        }
                    }
                    ForEach(localDraft.participants) { p in
                        let assigned = item.assigneeIds.contains(p.id)
                        assigneeChip(label: p.name, selected: assigned, tint: Palette.yellow) {
                            if let idx = localDraft.items.firstIndex(where: { $0.id == item.id }) {
                                if assigned {
                                    localDraft.items[idx].assigneeIds.removeAll { $0 == p.id }
                                } else {
                                    localDraft.items[idx].assigneeIds.append(p.id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .biloCard(cornerRadius: 14)
    }

    private func feeRow(
        title: String,
        text: Binding<String>,
        mode: Binding<SplitFeeMode>,
        computedAmount: Double,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 66, alignment: .leading)

            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .tint(Palette.accent)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(Palette.paper.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onChange(of: text.wrappedValue) { _, newValue in
                    onChange(parseDouble(newValue))
                }

            Button {
                withAnimation(.biloSelection) {
                    mode.wrappedValue = mode.wrappedValue == .percent ? .fixed : .percent
                }
            } label: {
                Text(mode.wrappedValue == .percent ? "%" : currencySymbol)
                    .font(.cabin(size: 13, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 42, height: 36)
                    .background(Palette.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            if abs(computedAmount) > 0.5 {
                Text(computedAmount < 0 ? "-\(formatMoney(abs(computedAmount)))" : formatMoney(computedAmount))
                    .font(.cabin(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(minWidth: 64, alignment: .trailing)
            }
        }
    }

    private func itemizedPersonRow(name: String, subtotal: Double, total: Double, isMe: Bool) -> some View {
        HStack {
            Text(name)
                .font(.cabin(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(formatMoney(total))
                    .font(.cabin(size: 15, weight: .bold))
                    .foregroundStyle(isMe ? Palette.accent : Palette.ink)
                if abs(total - subtotal) > 0.5 {
                    Text("items \(formatMoney(subtotal))")
                        .font(.cabin(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .biloCard(cornerRadius: 14)
    }

    // MARK: - Summary & Actions

    private var summaryCard: some View {
        let calc = calculation
        return HStack(spacing: 0) {
            summaryMetric(title: "Total paid", value: formatMoney(calc.totalAmount), tint: Palette.ink)
            Rectangle().fill(Palette.line).frame(width: 1, height: 30).padding(.horizontal, 8)
            summaryMetric(title: "My share", value: formatMoney(calc.myShare), tint: Palette.accent)
            Rectangle().fill(Palette.line).frame(width: 1, height: 30).padding(.horizontal, 8)
            summaryMetric(title: "Owed to me", value: formatMoney(calc.totalOthersShare), tint: Palette.yellow)
        }
        .padding(14)
        .biloCard(cornerRadius: 18)
    }

    private func summaryMetric(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.cabin(size: 11, weight: .bold))
                .foregroundStyle(Palette.muted)
            Text(value)
                .font(.cabin(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actionButtonsRow: some View {
        HStack(spacing: 10) {
            Button {
                UIPasteboard.general.string = breakdownShareText
                withAnimation(.biloSelection) { copiedBreakdown = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    withAnimation(.biloSelection) { copiedBreakdown = false }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: copiedBreakdown ? "checkmark" : "doc.on.doc")
                    Text(copiedBreakdown ? "Copied!" : "Copy")
                }
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .biloCard(cornerRadius: 14)
            }
            .buttonStyle(.biloSpring(scale: 0.96))

            ShareLink(item: breakdownShareText) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                    Text("Share")
                }
                .font(.cabin(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .biloCard(cornerRadius: 14)
            }
            .buttonStyle(.biloSpring(scale: 0.96))

            Button {
                withAnimation(.biloSelection) {
                    localDraft = ExpenseSplitDraft()
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.coral)
                    .frame(width: 44, height: 44)
                    .background(Palette.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.biloSpring(scale: 0.94))
            .accessibilityLabel("Clear split")
        }
    }

    private func warningBanner(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(text)
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(color)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Pin Custom Amount Sheet

    private func pinAmountSheet(for target: PinTarget) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("Custom share for \(target.displayName)")
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.muted)

                HStack(spacing: 8) {
                    Text(currencySymbol)
                        .font(.cabin(size: 22, weight: .bold))
                        .foregroundStyle(Palette.muted)
                    TextField("0", text: $pinAmountText)
                        .keyboardType(.decimalPad)
                        .font(.cabin(size: 28, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .tint(Palette.accent)
                }
                .padding(14)
                .biloCard(cornerRadius: 16)

                Text("Remaining balance will automatically split equally among unpinned people.")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)

                Spacer()
            }
            .padding(18)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Pin Custom Amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { editingPinTarget = nil }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        let val = max(parseDouble(pinAmountText), 0)
                        withAnimation(.biloSelection) {
                            switch target {
                            case .me:
                                localDraft.myPinnedAmount = val
                            case .participant(let id, _):
                                if let idx = localDraft.participants.firstIndex(where: { $0.id == id }) {
                                    localDraft.participants[idx].isPinned = true
                                    localDraft.participants[idx].pinnedAmount = val
                                }
                            }
                        }
                        editingPinTarget = nil
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                }
            }
        }
        .presentationDetents([.height(270)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
    }

    // MARK: - Actions

    private func addNewPerson() {
        let trimmed = newPersonName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !localDraft.participants.contains(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            withAnimation(.biloSelection) {
                localDraft.participants.append(SplitParticipant(name: trimmed))
            }
        }
        newPersonName = ""
    }

    private func toggleRecentPerson(_ name: String) {
        if let idx = localDraft.participants.firstIndex(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            removeParticipant(id: localDraft.participants[idx].id)
        } else {
            withAnimation(.biloSelection) {
                localDraft.participants.append(SplitParticipant(name: name))
            }
        }
    }

    private func removeParticipant(id: UUID) {
        withAnimation(.biloSelection) {
            localDraft.participants.removeAll { $0.id == id }
            newItemAssigneeIds.remove(id)
            for idx in localDraft.items.indices {
                localDraft.items[idx].assigneeIds.removeAll { $0 == id }
            }
        }
    }

    private func addNewItem() {
        let price = parseDouble(newItemPriceText)
        guard price > 0 else { return }
        let assignees = Array(newItemAssigneeIds)
        guard newItemAssignedToMe || !assignees.isEmpty else { return }
        let item = SplitLineItem(
            name: newItemName.trimmingCharacters(in: .whitespacesAndNewlines),
            price: price,
            assignedToMe: newItemAssignedToMe,
            assigneeIds: assignees
        )
        withAnimation(.biloSelection) {
            localDraft.items.append(item)
        }
        newItemName = ""
        newItemPriceText = ""
    }

    private func applyAndDismiss() {
        if localDraft.isActive && localDraft.mode == .itemized {
            let calc = calculation
            if calc.totalAmount > 0 {
                transactionTotal = calc.totalAmount
            }
        }
        draft = localDraft
        dismiss()
    }

    private func parseDouble(_ text: String) -> Double {
        let normalized = text.replacingOccurrences(of: ",", with: "")
            .filter { $0.isNumber || $0 == "." }
        return Double(normalized) ?? 0
    }

    private func formatNumberInput(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value.rounded()))
        }
        return String(format: "%.2f", value)
    }
}
