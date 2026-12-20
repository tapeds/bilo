import Foundation
import SwiftData

struct SplitRepaymentSelection: Hashable, Sendable {
    let splitId: UUID
    let participantId: UUID
}

extension FinanceLedger {
    static func repaymentTitle(for participantNames: [String]) -> String {
        var uniqueNames: [String] = []
        var seen = Set<String>()
        for raw in participantNames {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                uniqueNames.append(trimmed)
            }
        }
        switch uniqueNames.count {
        case 0:
            return "Repayment"
        case 1:
            return "Repayment from \(uniqueNames[0])"
        case 2:
            return "Repayment from \(uniqueNames[0]), \(uniqueNames[1])"
        default:
            return "Repayment from \(uniqueNames[0]) + \(uniqueNames.count - 1) others"
        }
    }

    func fetchSplit(id: UUID?) -> FinanceExpenseSplit? {
        guard let id else { return nil }
        let descriptor = FetchDescriptor<FinanceExpenseSplit>(predicate: #Predicate { $0.id == id })
        return (try? modelContext.fetch(descriptor))?.first
    }

    @discardableResult
    func upsertSplit(
        draft: ExpenseSplitDraft,
        for transaction: FinanceTransaction
    ) -> FinanceExpenseSplit? {
        guard transaction.type == "Expense", draft.isActive else {
            removeSplit(for: transaction)
            return nil
        }

        let result = ExpenseSplitCalculator.calculate(draft: draft, transactionTotal: transaction.amount)
        let existing = fetchSplit(id: transaction.splitId)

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

    func removeSplit(for transaction: FinanceTransaction) {
        if let split = fetchSplit(id: transaction.splitId) {
            modelContext.delete(split)
        }
        transaction.splitId = nil
        transaction.personalAmount = nil
    }

    func recordSplitRepayment(
        split: FinanceExpenseSplit,
        participantId: UUID,
        amount: Double,
        receivingAccountName: String,
        date: Date = .now,
        accounts: [FinanceAccount]? = nil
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
            accounts: accounts
        )
    }

    func recordPersonRepayment(
        personName: String,
        splits: [FinanceExpenseSplit],
        amount: Double,
        receivingAccountName: String,
        date: Date = .now,
        accounts: [FinanceAccount]? = nil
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
            accounts: accounts
        )
    }

    func recordSelectedSplitRepayments(
        selections: Set<SplitRepaymentSelection>,
        splits: [FinanceExpenseSplit],
        amount: Double,
        receivingAccountName: String,
        date: Date = .now,
        accounts: [FinanceAccount]? = nil,
        draftId: UUID? = nil
    ) {
        guard amount > 0, !selections.isEmpty else { return }
        let sortedSplits = splits
            .filter { split in selections.contains { $0.splitId == split.id } }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date {
                    return lhs.date < rhs.date
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }

        var remainingToApply = amount
        var firstSplitId: UUID? = nil
        var firstWorkspaceId: UUID? = nil
        var matchedNames: [String] = []

        for split in sortedSplits {
            var participants = split.participants
            var modified = false
            for idx in participants.indices {
                let selection = SplitRepaymentSelection(splitId: split.id, participantId: participants[idx].id)
                guard selections.contains(selection) else { continue }
                let owed = participants[idx].remainingAmount
                guard owed > 0.01, remainingToApply > 0.01 else { continue }

                let applied = min(remainingToApply, owed)
                participants[idx].paidAmount += applied
                remainingToApply -= applied
                modified = true
                if firstSplitId == nil {
                    firstSplitId = split.id
                    firstWorkspaceId = split.workspaceId
                }
                matchedNames.append(participants[idx].name)
                appendRepaymentEntry(
                    to: split,
                    participant: participants[idx],
                    amount: applied,
                    accountName: receivingAccountName,
                    date: date
                )
            }
            if modified {
                split.participants = participants
            }
        }

        guard let primarySplitId = firstSplitId else { return }
        insertReimbursementTransaction(
            fromName: matchedNames.first ?? "",
            title: Self.repaymentTitle(for: matchedNames),
            amount: amount,
            accountName: receivingAccountName,
            date: date,
            workspaceId: firstWorkspaceId,
            splitId: primarySplitId,
            accounts: accounts
        )

        if let draftId {
            onRemoveDraft(draftId)
        }
    }

    private func appendRepaymentEntry(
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

    private func insertReimbursementTransaction(
        fromName: String,
        title: String? = nil,
        amount: Double,
        accountName: String,
        date: Date,
        workspaceId: UUID?,
        splitId: UUID?,
        accounts: [FinanceAccount]?
    ) {
        let resolvedAccounts = accounts ?? (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let receivingAccount = Self.matchingAccount(id: nil, named: accountName, workspaceId: workspaceId, in: resolvedAccounts)
        let reimbursementTx = FinanceTransaction(
            title: title ?? Self.repaymentTitle(for: [fromName]),
            amount: amount,
            type: "Reimbursement",
            accountName: receivingAccount?.name ?? accountName,
            categoryName: "Reimbursement",
            date: date,
            workspaceId: workspaceId,
            splitId: splitId,
            accountId: receivingAccount?.ensureEntityId()
        )
        modelContext.insert(reimbursementTx)
        Self.applyBalanceChange(for: reimbursementTx, accounts: resolvedAccounts, in: modelContext)
        onCommit(modelContext)
    }
}
