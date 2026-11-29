import Foundation
import SwiftData

struct ExpenseSplitDraft: Equatable {
    var mode: SplitMode = .equalCustom
    var includeMe: Bool = true
    var myPinnedAmount: Double? = nil
    var participants: [SplitParticipant] = []
    var items: [SplitLineItem] = []
    var taxMode: SplitFeeMode = .percent
    var taxValue: Double = 0
    var serviceMode: SplitFeeMode = .percent
    var serviceValue: Double = 0
    var discountMode: SplitFeeMode = .fixed
    var discountValue: Double = 0

    var isActive: Bool {
        !participants.isEmpty
    }

    init(
        mode: SplitMode = .equalCustom,
        includeMe: Bool = true,
        myPinnedAmount: Double? = nil,
        participants: [SplitParticipant] = [],
        items: [SplitLineItem] = [],
        taxMode: SplitFeeMode = .percent,
        taxValue: Double = 0,
        serviceMode: SplitFeeMode = .percent,
        serviceValue: Double = 0,
        discountMode: SplitFeeMode = .fixed,
        discountValue: Double = 0
    ) {
        self.mode = mode
        self.includeMe = includeMe
        self.myPinnedAmount = myPinnedAmount
        self.participants = participants
        self.items = items
        self.taxMode = taxMode
        self.taxValue = taxValue
        self.serviceMode = serviceMode
        self.serviceValue = serviceValue
        self.discountMode = discountMode
        self.discountValue = discountValue
    }

    init(from split: FinanceExpenseSplit) {
        self.mode = split.mode
        self.includeMe = split.includeMe
        self.myPinnedAmount = split.myPinnedAmount
        self.participants = split.participants
        self.items = split.items
        self.taxMode = split.taxMode
        self.taxValue = split.taxValue
        self.serviceMode = split.serviceMode
        self.serviceValue = split.serviceValue
        self.discountMode = split.discountMode
        self.discountValue = split.discountValue
    }
}

struct SplitCalculationResult: Equatable {
    let mySubtotal: Double
    let myShare: Double
    let participants: [SplitParticipant]
    let participantSubtotals: [UUID: Double]
    let itemsSubtotal: Double
    let taxAmount: Double
    let serviceAmount: Double
    let discountAmount: Double
    let totalAmount: Double
    let isOverAllocated: Bool
    let overflowAmount: Double
    let unassignedRemainder: Double
    let unassignedItemCount: Int

    var totalOthersShare: Double {
        participants.reduce(0.0) { $0 + $1.computedAmount }
    }

    var isValid: Bool {
        !participants.isEmpty && !isOverAllocated && unassignedItemCount == 0 && totalAmount > 0
    }
}

struct SplitPersonSummary: Identifiable, Equatable {
    let name: String
    let totalOwed: Double
    let totalOriginal: Double
    let totalRepaid: Double
    let unsettledCount: Int
    let splitIds: [UUID]
    var id: String { name.lowercased() }
}

enum ExpenseSplitCalculator {

    static func calculate(draft: ExpenseSplitDraft, transactionTotal: Double) -> SplitCalculationResult {
        switch draft.mode {
        case .equalCustom:
            return calculateEqualCustom(
                total: max(transactionTotal, 0),
                includeMe: draft.includeMe,
                myPinnedAmount: draft.myPinnedAmount,
                participants: draft.participants
            )
        case .itemized:
            return calculateItemized(
                items: draft.items,
                participants: draft.participants,
                taxMode: draft.taxMode,
                taxValue: draft.taxValue,
                serviceMode: draft.serviceMode,
                serviceValue: draft.serviceValue,
                discountMode: draft.discountMode,
                discountValue: draft.discountValue
            )
        }
    }

    static func calculateEqualCustom(
        total: Double,
        includeMe: Bool,
        myPinnedAmount: Double?,
        participants: [SplitParticipant]
    ) -> SplitCalculationResult {
        let safeTotal = max(total, 0)
        var pinnedSum = 0.0
        var unpinnedCount = 0

        if includeMe {
            if let myPinned = myPinnedAmount {
                pinnedSum += max(myPinned, 0)
            } else {
                unpinnedCount += 1
            }
        }

        for p in participants {
            if p.isPinned, let pinned = p.pinnedAmount {
                pinnedSum += max(pinned, 0)
            } else {
                unpinnedCount += 1
            }
        }

        let remaining = safeTotal - pinnedSum
        let isOverAllocated = remaining < -0.5
        let overflowAmount = isOverAllocated ? abs(remaining) : 0
        let equalShare = (unpinnedCount > 0 && remaining > 0) ? (remaining / Double(unpinnedCount)) : 0
        let unassignedRemainder = (unpinnedCount == 0 && remaining > 0.5) ? remaining : 0

        let myShare: Double
        if !includeMe {
            myShare = 0
        } else if let myPinned = myPinnedAmount {
            myShare = max(myPinned, 0)
        } else {
            myShare = equalShare
        }

        var updatedParticipants: [SplitParticipant] = []
        var subtotals: [UUID: Double] = [:]
        for p in participants {
            var copy = p
            let share: Double
            if p.isPinned, let pinned = p.pinnedAmount {
                share = max(pinned, 0)
            } else {
                share = equalShare
            }
            copy.computedAmount = share
            updatedParticipants.append(copy)
            subtotals[copy.id] = share
        }

        return SplitCalculationResult(
            mySubtotal: myShare,
            myShare: myShare,
            participants: updatedParticipants,
            participantSubtotals: subtotals,
            itemsSubtotal: safeTotal,
            taxAmount: 0,
            serviceAmount: 0,
            discountAmount: 0,
            totalAmount: safeTotal,
            isOverAllocated: isOverAllocated,
            overflowAmount: overflowAmount,
            unassignedRemainder: unassignedRemainder,
            unassignedItemCount: 0
        )
    }

    static func calculateItemized(
        items: [SplitLineItem],
        participants: [SplitParticipant],
        taxMode: SplitFeeMode,
        taxValue: Double,
        serviceMode: SplitFeeMode,
        serviceValue: Double,
        discountMode: SplitFeeMode,
        discountValue: Double
    ) -> SplitCalculationResult {
        let validIds = Set(participants.map(\.id))
        var mySubtotal = 0.0
        var participantSubtotals: [UUID: Double] = Dictionary(uniqueKeysWithValues: participants.map { ($0.id, 0.0) })
        var assignedSubtotal = 0.0
        var unassignedItemCount = 0

        for item in items where item.price > 0 {
            let validAssignees = item.assigneeIds.filter { validIds.contains($0) }
            let count = validAssignees.count + (item.assignedToMe ? 1 : 0)
            guard count > 0 else {
                unassignedItemCount += 1
                continue
            }
            let unitShare = item.price / Double(count)
            assignedSubtotal += item.price
            if item.assignedToMe {
                mySubtotal += unitShare
            }
            for id in validAssignees {
                participantSubtotals[id, default: 0] += unitShare
            }
        }

        let safeTax = max(taxValue, 0)
        let safeService = max(serviceValue, 0)
        let safeDiscount = max(discountValue, 0)

        let taxAmount: Double = switch taxMode {
        case .percent: assignedSubtotal * (safeTax / 100.0)
        case .fixed: safeTax
        }

        let serviceAmount: Double = switch serviceMode {
        case .percent: assignedSubtotal * (safeService / 100.0)
        case .fixed: safeService
        }

        let discountAmount: Double = switch discountMode {
        case .percent: assignedSubtotal * (safeDiscount / 100.0)
        case .fixed: safeDiscount
        }

        let netExtras = taxAmount + serviceAmount - discountAmount
        let grandTotal = max(assignedSubtotal + netExtras, 0)

        let myRatio = assignedSubtotal > 0 ? (mySubtotal / assignedSubtotal) : 0
        let myShare = max(mySubtotal + netExtras * myRatio, 0)

        var updatedParticipants: [SplitParticipant] = []
        for p in participants {
            var copy = p
            let sub = participantSubtotals[p.id] ?? 0
            let ratio = assignedSubtotal > 0 ? (sub / assignedSubtotal) : 0
            copy.computedAmount = max(sub + netExtras * ratio, 0)
            updatedParticipants.append(copy)
        }

        return SplitCalculationResult(
            mySubtotal: mySubtotal,
            myShare: myShare,
            participants: updatedParticipants,
            participantSubtotals: participantSubtotals,
            itemsSubtotal: assignedSubtotal,
            taxAmount: taxAmount,
            serviceAmount: serviceAmount,
            discountAmount: discountAmount,
            totalAmount: grandTotal,
            isOverAllocated: false,
            overflowAmount: 0,
            unassignedRemainder: 0,
            unassignedItemCount: unassignedItemCount
        )
    }

    static func formatBreakdownText(
        title: String,
        date: Date,
        currencyCode: String,
        draft: ExpenseSplitDraft,
        transactionTotal: Double
    ) -> String {
        let result = calculate(draft: draft, transactionTotal: transactionTotal)
        let fmt: (Double) -> String = { amount in
            MoneyFormatter.formatCurrency(amount, code: currencyCode)
        }

        var lines: [String] = []
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append("\(cleanTitle.isEmpty ? "Group Split" : cleanTitle) — \(date.formatted(.dateTime.month(.abbreviated).day().year()))")
        lines.append("Total: \(fmt(result.totalAmount))")

        if draft.mode == .itemized && !draft.items.isEmpty {
            lines.append("")
            lines.append("Items:")
            let nameById = Dictionary(uniqueKeysWithValues: result.participants.map { ($0.id, $0.name) })
            for item in draft.items where item.price > 0 {
                var assignees: [String] = []
                if item.assignedToMe { assignees.append("Me") }
                for id in item.assigneeIds {
                    if let name = nameById[id] { assignees.append(name) }
                }
                let itemLabel = item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Item" : item.name
                let who = assignees.isEmpty ? "Unassigned" : assignees.joined(separator: ", ")
                lines.append("• \(itemLabel): \(fmt(item.price)) (\(who))")
            }
            if result.taxAmount > 0.5 {
                let suffix = draft.taxMode == .percent ? " (\(MoneyFormatter.formatPercent(draft.taxValue))%)" : ""
                lines.append("• Tax\(suffix): \(fmt(result.taxAmount))")
            }
            if result.serviceAmount > 0.5 {
                let suffix = draft.serviceMode == .percent ? " (\(MoneyFormatter.formatPercent(draft.serviceValue))%)" : ""
                lines.append("• Service\(suffix): \(fmt(result.serviceAmount))")
            }
            if result.discountAmount > 0.5 {
                let suffix = draft.discountMode == .percent ? " (\(MoneyFormatter.formatPercent(draft.discountValue))%)" : ""
                lines.append("• Discount\(suffix): -\(fmt(result.discountAmount))")
            }
        }

        lines.append("")
        lines.append("Breakdown:")
        if result.myShare > 0.5 || draft.includeMe {
            lines.append("• Me: \(fmt(result.myShare))")
        }
        for p in result.participants {
            let status: String
            if p.paidAmount > 0.5 && p.isSettled {
                status = " (Paid)"
            } else if p.paidAmount > 0.5 {
                status = " (Remaining: \(fmt(p.remainingAmount)))"
            } else {
                status = ""
            }
            lines.append("• \(p.name): \(fmt(p.computedAmount))\(status)")
        }

        return lines.joined(separator: "\n")
    }

    static func formatBreakdownText(for split: FinanceExpenseSplit, currencyCode: String) -> String {
        formatBreakdownText(
            title: split.transactionTitle,
            date: split.date,
            currencyCode: currencyCode,
            draft: ExpenseSplitDraft(from: split),
            transactionTotal: split.totalAmount
        )
    }
}

enum ExpenseSplitService {

    /// Creates or updates the `FinanceExpenseSplit` linked to `transaction` and sets `transaction.splitId` & `transaction.personalAmount`.
    @discardableResult
    static func upsertSplit(
        draft: ExpenseSplitDraft,
        for transaction: FinanceTransaction,
        in modelContext: ModelContext
    ) -> FinanceExpenseSplit? {
        guard transaction.type == "Expense", draft.isActive else {
            removeSplit(for: transaction, in: modelContext)
            return nil
        }

        let result = ExpenseSplitCalculator.calculate(draft: draft, transactionTotal: transaction.amount)
        let existing = fetchSplit(id: transaction.splitId, in: modelContext)

        // Preserve paidAmount for participants matched by id or case-insensitive name
        let existingParticipants = existing?.participants ?? []
        let mergedParticipants: [SplitParticipant] = result.participants.map { p in
            var copy = p
            if let match = existingParticipants.first(where: { $0.id == p.id })
                ?? existingParticipants.first(where: { $0.name.localizedCaseInsensitiveCompare(p.name) == .orderedSame }) {
                copy.paidAmount = match.paidAmount
            }
            return copy
        }

        let split: FinanceExpenseSplit
        if let existing {
            split = existing
            split.transactionTitle = transaction.title
            split.totalAmount = transaction.amount
            split.myShare = result.myShare
            split.includeMe = draft.includeMe
            split.myPinnedAmount = draft.myPinnedAmount
            split.mode = draft.mode
            split.taxMode = draft.taxMode
            split.taxValue = draft.taxValue
            split.serviceMode = draft.serviceMode
            split.serviceValue = draft.serviceValue
            split.discountMode = draft.discountMode
            split.discountValue = draft.discountValue
            split.date = transaction.date
            split.accountName = transaction.accountName
            split.categoryName = transaction.categoryName
            split.workspaceId = transaction.workspaceId
            split.participants = mergedParticipants
            split.items = draft.items
        } else {
            split = FinanceExpenseSplit(
                transactionTitle: transaction.title,
                totalAmount: transaction.amount,
                myShare: result.myShare,
                includeMe: draft.includeMe,
                myPinnedAmount: draft.myPinnedAmount,
                mode: draft.mode,
                taxMode: draft.taxMode,
                taxValue: draft.taxValue,
                serviceMode: draft.serviceMode,
                serviceValue: draft.serviceValue,
                discountMode: draft.discountMode,
                discountValue: draft.discountValue,
                date: transaction.date,
                accountName: transaction.accountName,
                categoryName: transaction.categoryName,
                workspaceId: transaction.workspaceId,
                participants: mergedParticipants,
                items: draft.items
            )
            modelContext.insert(split)
        }

        transaction.splitId = split.id
        transaction.personalAmount = result.myShare
        return split
    }

    static func removeSplit(for transaction: FinanceTransaction, in modelContext: ModelContext) {
        if let split = fetchSplit(id: transaction.splitId, in: modelContext) {
            modelContext.delete(split)
        }
        transaction.splitId = nil
        transaction.personalAmount = nil
    }

    static func fetchSplit(id: UUID?, in modelContext: ModelContext) -> FinanceExpenseSplit? {
        guard let id else { return nil }
        let descriptor = FetchDescriptor<FinanceExpenseSplit>(predicate: #Predicate { $0.id == id })
        return (try? modelContext.fetch(descriptor))?.first
    }

    private static func appendRepaymentEntry(
        to split: FinanceExpenseSplit,
        participant: SplitParticipant,
        amount: Double,
        accountName: String,
        date: Date
    ) {
        var repayments = split.repayments
        repayments.append(
            SplitRepayment(
                participantId: participant.id,
                participantName: participant.name,
                amount: amount,
                accountName: accountName,
                date: date
            )
        )
        split.repayments = repayments
    }

    private static func insertReimbursementTransaction(
        fromName: String,
        amount: Double,
        accountName: String,
        date: Date,
        workspaceId: UUID?,
        splitId: UUID?,
        accounts: [FinanceAccount]?,
        in modelContext: ModelContext
    ) {
        let reimbursementTx = FinanceTransaction(
            title: "Repayment from \(fromName)",
            amount: amount,
            type: "Reimbursement",
            accountName: accountName,
            categoryName: "Reimbursement",
            date: date,
            workspaceId: workspaceId,
            splitId: splitId
        )
        modelContext.insert(reimbursementTx)
        FinanceSyncCoordinator.applyBalanceChange(for: reimbursementTx, accounts: accounts, in: modelContext)
        FinanceSyncCoordinator.saveAndSync(modelContext)
    }

    /// Records a full or partial repayment for a single participant on a specific split.
    static func recordRepayment(
        split: FinanceExpenseSplit,
        participantId: UUID,
        amount: Double,
        receivingAccountName: String,
        date: Date = .now,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        guard amount > 0 else { return }
        var participants = split.participants
        guard let idx = participants.firstIndex(where: { $0.id == participantId }) else { return }

        let applied = min(amount, participants[idx].remainingAmount)
        guard applied > 0 else { return }

        participants[idx].paidAmount += applied
        split.participants = participants
        appendRepaymentEntry(to: split, participant: participants[idx], amount: applied, accountName: receivingAccountName, date: date)
        insertReimbursementTransaction(
            fromName: participants[idx].name,
            amount: applied,
            accountName: receivingAccountName,
            date: date,
            workspaceId: split.workspaceId,
            splitId: split.id,
            accounts: accounts,
            in: modelContext
        )
    }

    /// Applies a full or partial repayment from a person across all their unsettled splits (oldest first).
    static func recordPersonRepayment(
        personName: String,
        splits: [FinanceExpenseSplit],
        amount: Double,
        receivingAccountName: String,
        date: Date = .now,
        accounts: [FinanceAccount]? = nil,
        in modelContext: ModelContext
    ) {
        guard amount > 0 else { return }
        let sortedSplits = splits.sorted { $0.date < $1.date }
        var remainingToApply = amount
        var totalApplied = 0.0
        var firstSplitId: UUID? = nil

        for split in sortedSplits {
            guard remainingToApply > 0.01 else { break }
            var participants = split.participants
            var modified = false
            for idx in participants.indices {
                guard remainingToApply > 0.01 else { break }
                guard participants[idx].name.localizedCaseInsensitiveCompare(personName) == .orderedSame else { continue }
                let owed = participants[idx].remainingAmount
                guard owed > 0.01 else { continue }

                let applied = min(remainingToApply, owed)
                participants[idx].paidAmount += applied
                remainingToApply -= applied
                totalApplied += applied
                modified = true
                if firstSplitId == nil { firstSplitId = split.id }

                appendRepaymentEntry(to: split, participant: participants[idx], amount: applied, accountName: receivingAccountName, date: date)
            }
            if modified {
                split.participants = participants
            }
        }

        guard totalApplied > 0 else { return }
        insertReimbursementTransaction(
            fromName: personName,
            amount: totalApplied,
            accountName: receivingAccountName,
            date: date,
            workspaceId: sortedSplits.first?.workspaceId,
            splitId: firstSplitId,
            accounts: accounts,
            in: modelContext
        )
    }

    static func recentPeopleNames(from splits: [FinanceExpenseSplit]) -> [String] {
        let sorted = splits.sorted { $0.date > $1.date }
        var seen = Set<String>()
        var result: [String] = []
        for split in sorted {
            for p in split.participants {
                let trimmed = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let key = trimmed.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    result.append(trimmed)
                }
            }
        }
        return result
    }

    static func personSummaries(from splits: [FinanceExpenseSplit]) -> [SplitPersonSummary] {
        struct Acc {
            var displayName: String
            var totalOwed: Double = 0
            var totalOriginal: Double = 0
            var totalRepaid: Double = 0
            var unsettledCount: Int = 0
            var splitIds: [UUID] = []
        }

        var map: [String: Acc] = [:]
        for split in splits {
            for p in split.participants {
                let trimmed = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let key = trimmed.lowercased()
                var acc = map[key] ?? Acc(displayName: trimmed)
                acc.totalOwed += p.remainingAmount
                acc.totalOriginal += p.computedAmount
                acc.totalRepaid += min(p.paidAmount, p.computedAmount)
                if !p.isSettled {
                    acc.unsettledCount += 1
                }
                if !acc.splitIds.contains(split.id) {
                    acc.splitIds.append(split.id)
                }
                map[key] = acc
            }
        }

        return map.values
            .map {
                SplitPersonSummary(
                    name: $0.displayName,
                    totalOwed: $0.totalOwed,
                    totalOriginal: $0.totalOriginal,
                    totalRepaid: $0.totalRepaid,
                    unsettledCount: $0.unsettledCount,
                    splitIds: $0.splitIds
                )
            }
            .sorted { a, b in
                if abs(a.totalOwed - b.totalOwed) > 0.5 {
                    return a.totalOwed > b.totalOwed
                }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
    }
}
