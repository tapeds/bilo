import Foundation

struct ActiveInstallmentStatus: Identifiable {
    let transaction: FinanceTransaction
    let totalMonths: Int
    let billedMonths: Int
    let remainingMonths: Int
    let monthlyAmount: Int
    let remainingAmount: Int
    let nextSliceDueDate: Date?

    var id: ObjectIdentifier { ObjectIdentifier(transaction) }
}

struct CreditStatementSummary {
    let account: FinanceAccount
    /// Total outstanding debt owed across billed, unbilled, and future installment slices.
    let totalOwed: Int
    /// Amount due on `nextDueDate` (either the closed statement balance, overdue balance, or current open cycle running spend if statement not yet closed).
    let dueAmount: Int
    /// Amount from closed statement(s) that is currently billed and unpaid.
    let billedUnpaidAmount: Int
    /// Spending made after the last closed statement cutoff (due in the following cycle).
    let unbilledAmount: Int
    /// Remaining principal/fees locked into future installment months beyond the active cycle.
    let futureInstallmentsAmount: Int
    /// Next payment due date for this account.
    let nextDueDate: Date
    /// Statement cutoff date corresponding to `nextDueDate`.
    let statementCutoffDate: Date
    /// True if there is an unpaid balance from a statement whose due date has already passed.
    let isOverdue: Bool
    /// True if the statement for `nextDueDate` has already closed and is awaiting payment.
    let isStatementClosed: Bool
    /// Active multi-month installment plans with remaining slices.
    let activeInstallments: [ActiveInstallmentStatus]
    /// All credit charge transactions associated with this account (newest first).
    let charges: [FinanceTransaction]
    /// All credit payment transactions associated with this account (newest first).
    let payments: [FinanceTransaction]

    /// The amount that should appear in Upcoming Bills / reminders for `nextDueDate`.
    var upcomingDueForBills: Int {
        if billedUnpaidAmount > 0 {
            return billedUnpaidAmount
        }
        return dueAmount
    }
}

struct UpcomingCreditObligation: Identifiable {
    let account: FinanceAccount
    let summary: CreditStatementSummary
    var id: String { "\(account.name)-\(summary.nextDueDate.timeIntervalSince1970)" }
    var title: String { account.name }
    var amount: Int { summary.upcomingDueForBills }
    var dueDate: Date { summary.nextDueDate }
    var isOverdue: Bool { summary.isOverdue }
}

enum CreditAccountCalculator {
    // MARK: - Date Helpers

    /// Returns a valid start-of-day date for `(year, month, day)`, clamping `day` to the month's actual length.
    static func clampedDate(year: Int, month: Int, day: Int, calendar: Calendar = .current) -> Date {
        var baseComps = DateComponents()
        baseComps.year = year
        baseComps.month = month
        baseComps.day = 1
        guard let firstOfMonth = calendar.date(from: baseComps),
              let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return calendar.startOfDay(for: .now)
        }
        let clampedDay = day.clamped(to: dayRange.lowerBound...(dayRange.upperBound - 1))
        var targetComps = DateComponents()
        targetComps.year = year
        targetComps.month = month
        targetComps.day = clampedDay
        return calendar.startOfDay(for: calendar.date(from: targetComps) ?? firstOfMonth)
    }

    /// Shifts a `(year, month)` by `offset` months and returns the clamped date for `day`.
    static func shiftedClampedDate(from date: Date, monthOffset: Int, day: Int, calendar: Calendar = .current) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        guard let baseFirst = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)),
              let shifted = calendar.date(byAdding: .month, value: monthOffset, to: baseFirst) else {
            return calendar.startOfDay(for: date)
        }
        let shiftedComps = calendar.dateComponents([.year, .month], from: shifted)
        return clampedDate(year: shiftedComps.year ?? 2026, month: shiftedComps.month ?? 1, day: day, calendar: calendar)
    }

    /// Computes the payment due date for a statement closing on `cutoffDate`.
    /// If `dueDay > statementDay`, due date is in the same calendar month; otherwise it's in the next month.
    static func dueDate(forCutoff cutoffDate: Date, statementDay: Int, dueDay: Int, calendar: Calendar = .current) -> Date {
        let monthOffset = dueDay > statementDay ? 0 : 1
        return shiftedClampedDate(from: cutoffDate, monthOffset: monthOffset, day: dueDay, calendar: calendar)
    }

    /// Returns the first statement cutoff date `>= startOfDay(date)`.
    static func firstCutoff(onOrAfter date: Date, statementDay: Int, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        let sameMonthCutoff = shiftedClampedDate(from: day, monthOffset: 0, day: statementDay, calendar: calendar)
        if day <= sameMonthCutoff {
            return sameMonthCutoff
        }
        return shiftedClampedDate(from: day, monthOffset: 1, day: statementDay, calendar: calendar)
    }

    /// Returns the most recent statement cutoff date `<= startOfDay(date)`.
    static func lastCutoff(onOrBefore date: Date, statementDay: Int, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        let sameMonthCutoff = shiftedClampedDate(from: day, monthOffset: 0, day: statementDay, calendar: calendar)
        if sameMonthCutoff <= day {
            return sameMonthCutoff
        }
        return shiftedClampedDate(from: day, monthOffset: -1, day: statementDay, calendar: calendar)
    }

    // MARK: - Charge Slice Expansion

    private struct ChargeSlice {
        let date: Date
        let cutoffDate: Date
        let categoryName: String
        let amount: Double
        let transaction: FinanceTransaction?
    }

    /// Expands a credit transaction into 1 (revolving) or `N` (installment) statement slices.
    private static func slices(
        for tx: FinanceTransaction,
        statementDay: Int,
        calendar: Calendar
    ) -> [ChargeSlice] {
        let firstCut = firstCutoff(onOrAfter: tx.date, statementDay: statementDay, calendar: calendar)
        let months = tx.effectiveInstallmentMonths
        let cat = tx.categoryName.isEmpty ? "Credit" : tx.categoryName

        if months <= 1 {
            return [ChargeSlice(date: tx.date, cutoffDate: firstCut, categoryName: cat, amount: tx.amount, transaction: tx)]
        }

        let monthly = tx.effectiveMonthlyInstallment
        var result: [ChargeSlice] = []
        result.reserveCapacity(months)
        var accumulated = 0.0
        for idx in 0..<months {
            let cutoff = shiftedClampedDate(from: firstCut, monthOffset: idx, day: statementDay, calendar: calendar)
            let sliceAmount: Double
            if idx == months - 1 {
                sliceAmount = max(tx.amount - accumulated, 0)
            } else {
                sliceAmount = monthly
                accumulated += monthly
            }
            let sliceDate = idx == 0 ? tx.date : cutoff
            result.append(ChargeSlice(date: sliceDate, cutoffDate: cutoff, categoryName: cat, amount: sliceAmount, transaction: tx))
        }
        return result
    }

    // MARK: - Statement Summary

    static func summarize(
        account: FinanceAccount,
        transactions: [FinanceTransaction],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> CreditStatementSummary {
        let today = calendar.startOfDay(for: referenceDate)
        let statementDay = account.effectiveStatementDay
        let dueDay = account.effectiveDueDay
        let totalOwed = account.owedAmount

        let accountCharges = transactions
            .filter { $0.type == "Expense" && $0.accountName == account.name && $0.title != "Initial balance" && $0.title != "Balance adjustment" }
            .sorted { $0.date > $1.date }

        let initialAndAdjustments = transactions
            .filter { $0.accountName == account.name && ($0.title == "Initial balance" || $0.title == "Balance adjustment") }

        let accountPayments = transactions
            .filter {
                ($0.type == "CreditPayment" && $0.creditPaymentAccountName == account.name)
                || ($0.type == "Transfer" && FinanceSyncCoordinator.targetAccountName(for: $0) == account.name)
            }
            .sorted { $0.date > $1.date }

        // Build all charge slices (including initial balance / balance adjustments as immediately billed).
        var allSlices: [ChargeSlice] = []
        for tx in accountCharges {
            allSlices.append(contentsOf: slices(for: tx, statementDay: statementDay, calendar: calendar))
        }
        for tx in initialAndAdjustments where tx.type == "Expense" {
            let cut = firstCutoff(onOrAfter: tx.date, statementDay: statementDay, calendar: calendar)
            allSlices.append(ChargeSlice(date: tx.date, cutoffDate: cut, categoryName: "Credit", amount: tx.amount, transaction: tx))
        }

        let totalPaid = accountPayments.reduce(0.0) { $0 + $1.amount }
            + initialAndAdjustments.filter { $0.type == "Income" }.reduce(0.0) { $0 + $1.amount }

        let lastClosedCutoff = lastCutoff(onOrBefore: today, statementDay: statementDay, calendar: calendar)
        let lastClosedDue = dueDate(forCutoff: lastClosedCutoff, statementDay: statementDay, dueDay: dueDay, calendar: calendar)
        let nextOpenCutoff = shiftedClampedDate(from: lastClosedCutoff, monthOffset: 1, day: statementDay, calendar: calendar)
        let nextOpenDue = dueDate(forCutoff: nextOpenCutoff, statementDay: statementDay, dueDay: dueDay, calendar: calendar)

        // Cumulative billed through lastClosedCutoff
        let billedThroughLastClosed = allSlices
            .filter { $0.cutoffDate <= lastClosedCutoff }
            .reduce(0.0) { $0 + $1.amount }
        let billedUnpaid = min(max((billedThroughLastClosed - totalPaid).roundedInt, 0), totalOwed)

        // Cumulative billed through nextOpenCutoff
        let billedThroughNextOpen = allSlices
            .filter { $0.cutoffDate <= nextOpenCutoff }
            .reduce(0.0) { $0 + $1.amount }
        let openCycleUnpaidTotal = min(max((billedThroughNextOpen - totalPaid).roundedInt, 0), totalOwed)

        let unbilled = max(openCycleUnpaidTotal - billedUnpaid, 0)
        let futureInstallments = max(totalOwed - openCycleUnpaidTotal, 0)

        let isOverdue: Bool
        let isStatementClosed: Bool
        let activeDueDate: Date
        let activeCutoffDate: Date
        let activeDueAmount: Int

        if billedUnpaid > 0 {
            // There is an unpaid closed statement balance.
            activeDueDate = lastClosedDue
            activeCutoffDate = lastClosedCutoff
            activeDueAmount = billedUnpaid
            isStatementClosed = true
            isOverdue = lastClosedDue < today
        } else if lastClosedDue >= today && totalOwed == 0 {
            // Paid off! Point to the next upcoming cycle.
            activeDueDate = nextOpenDue
            activeCutoffDate = nextOpenCutoff
            activeDueAmount = 0
            isStatementClosed = false
            isOverdue = false
        } else {
            // No unpaid closed statement — show the current open cycle's running balance due on nextOpenDue.
            activeDueDate = nextOpenDue
            activeCutoffDate = nextOpenCutoff
            activeDueAmount = openCycleUnpaidTotal
            isStatementClosed = false
            isOverdue = false
        }

        // Compute active installments
        let activeCutoffForInstallments = isStatementClosed ? lastClosedCutoff : nextOpenCutoff
        let activeInstallments: [ActiveInstallmentStatus] = accountCharges
            .filter(\.isInstallment)
            .compactMap { tx in
                let txSlices = slices(for: tx, statementDay: statementDay, calendar: calendar)
                let billedCount = txSlices.filter { $0.cutoffDate <= lastClosedCutoff }.count
                let remaining = max(tx.effectiveInstallmentMonths - billedCount, 0)
                guard remaining > 0 else { return nil }
                let remainingAmt = txSlices
                    .filter { $0.cutoffDate > lastClosedCutoff }
                    .reduce(0.0) { $0 + $1.amount }
                    .roundedInt
                let nextSlice = txSlices.first { $0.cutoffDate >= activeCutoffForInstallments }
                let nextSliceDue = nextSlice.map {
                    dueDate(forCutoff: $0.cutoffDate, statementDay: statementDay, dueDay: dueDay, calendar: calendar)
                }
                return ActiveInstallmentStatus(
                    transaction: tx,
                    totalMonths: tx.effectiveInstallmentMonths,
                    billedMonths: billedCount,
                    remainingMonths: remaining,
                    monthlyAmount: tx.effectiveMonthlyInstallment.roundedInt,
                    remainingAmount: remainingAmt,
                    nextSliceDueDate: nextSliceDue
                )
            }

        return CreditStatementSummary(
            account: account,
            totalOwed: totalOwed,
            dueAmount: activeDueAmount,
            billedUnpaidAmount: billedUnpaid,
            unbilledAmount: unbilled,
            futureInstallmentsAmount: futureInstallments,
            nextDueDate: activeDueDate,
            statementCutoffDate: activeCutoffDate,
            isOverdue: isOverdue,
            isStatementClosed: isStatementClosed,
            activeInstallments: activeInstallments,
            charges: accountCharges,
            payments: accountPayments
        )
    }

    // MARK: - FIFO Category Attribution for Payoffs

    /// Computes how a `paymentAmount` toward `account` should be attributed back to original purchase categories.
    /// Uses FIFO: prior payments consume the oldest slices first; remaining unpaid slices determine the category weights.
    static func categoryBreakdownForPayment(
        paymentAmount: Double,
        account: FinanceAccount,
        transactions: [FinanceTransaction],
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [String: Double] {
        guard paymentAmount > 0 else { return [:] }
        let statementDay = account.effectiveStatementDay

        let accountCharges = transactions
            .filter { $0.type == "Expense" && $0.accountName == account.name && $0.title != "Initial balance" && $0.title != "Balance adjustment" }

        let initialAndAdjustments = transactions
            .filter { $0.accountName == account.name && ($0.title == "Initial balance" || $0.title == "Balance adjustment") }

        let accountPayments = transactions
            .filter {
                ($0.type == "CreditPayment" && $0.creditPaymentAccountName == account.name)
                || ($0.type == "Transfer" && FinanceSyncCoordinator.targetAccountName(for: $0) == account.name)
            }

        var allSlices: [ChargeSlice] = []
        for tx in accountCharges {
            allSlices.append(contentsOf: slices(for: tx, statementDay: statementDay, calendar: calendar))
        }
        for tx in initialAndAdjustments where tx.type == "Expense" {
            let cut = firstCutoff(onOrAfter: tx.date, statementDay: statementDay, calendar: calendar)
            allSlices.append(ChargeSlice(date: tx.date, cutoffDate: cut, categoryName: "Credit", amount: tx.amount, transaction: tx))
        }

        // Sort chronologically by cutoff date, then transaction date
        allSlices.sort { a, b in
            if a.cutoffDate != b.cutoffDate { return a.cutoffDate < b.cutoffDate }
            return a.date < b.date
        }

        var priorPaidRemaining = accountPayments.reduce(0.0) { $0 + $1.amount }
            + initialAndAdjustments.filter { $0.type == "Income" }.reduce(0.0) { $0 + $1.amount }

        // Consume oldest slices with prior payments
        var unpaidSlices: [ChargeSlice] = []
        for slice in allSlices {
            if priorPaidRemaining >= slice.amount {
                priorPaidRemaining -= slice.amount
            } else if priorPaidRemaining > 0 {
                let remainingSlice = ChargeSlice(
                    date: slice.date,
                    cutoffDate: slice.cutoffDate,
                    categoryName: slice.categoryName,
                    amount: slice.amount - priorPaidRemaining,
                    transaction: slice.transaction
                )
                priorPaidRemaining = 0
                unpaidSlices.append(remainingSlice)
            } else {
                unpaidSlices.append(slice)
            }
        }

        guard !unpaidSlices.isEmpty else {
            return ["Credit": paymentAmount]
        }

        // Group unpaid slices by cutoff cycle so we attribute current statement first,
        // and proportionally within a cycle for partial payments.
        let groupedCutoffs = Array(Set(unpaidSlices.map(\.cutoffDate))).sorted()
        var remainingPayment = paymentAmount
        var breakdown: [String: Double] = [:]

        for cutoff in groupedCutoffs {
            guard remainingPayment > 0.0001 else { break }
            let cycleSlices = unpaidSlices.filter { $0.cutoffDate == cutoff }
            let cycleTotal = cycleSlices.reduce(0.0) { $0 + $1.amount }
            guard cycleTotal > 0 else { continue }

            if remainingPayment >= cycleTotal {
                for slice in cycleSlices {
                    breakdown[slice.categoryName, default: 0] += slice.amount
                }
                remainingPayment -= cycleTotal
            } else {
                // Partial payment within this cycle: attribute proportionally across categories in this cycle
                let ratio = remainingPayment / cycleTotal
                var distributed = 0.0
                let byCategory = Dictionary(grouping: cycleSlices, by: \.categoryName)
                    .mapValues { $0.reduce(0.0) { $0 + $1.amount } }
                let sortedCats = byCategory.keys.sorted()
                for (index, cat) in sortedCats.enumerated() {
                    let share: Double
                    if index == sortedCats.count - 1 {
                        share = max(remainingPayment - distributed, 0)
                    } else {
                        share = ((byCategory[cat] ?? 0) * ratio).rounded()
                        distributed += share
                    }
                    if share > 0 {
                        breakdown[cat, default: 0] += share
                    }
                }
                remainingPayment = 0
            }
        }

        if remainingPayment > 0.5 {
            breakdown["Credit", default: 0] += remainingPayment
        }

        return breakdown
    }

    // MARK: - Upcoming Obligations for Bills & Overview

    static func upcomingObligations(
        accounts: [FinanceAccount],
        transactions: [FinanceTransaction],
        days: Int,
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [UpcomingCreditObligation] {
        let clampedDays = max(days, 1)
        let start = calendar.startOfDay(for: referenceDate)
        guard let end = calendar.date(byAdding: .day, value: clampedDays, to: start) else {
            return []
        }

        return accounts
            .filter(\.isCreditAccount)
            .compactMap { account -> UpcomingCreditObligation? in
                let summary = summarize(account: account, transactions: transactions, referenceDate: referenceDate, calendar: calendar)
                guard summary.upcomingDueForBills > 0 else { return nil }
                let due = calendar.startOfDay(for: summary.nextDueDate)
                // Include overdue obligations AND obligations falling within [start, end)
                guard due < end else { return nil }
                return UpcomingCreditObligation(account: account, summary: summary)
            }
            .sorted { $0.dueDate < $1.dueDate }
    }

    static func allActiveObligations(
        accounts: [FinanceAccount],
        transactions: [FinanceTransaction],
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [UpcomingCreditObligation] {
        accounts
            .filter(\.isCreditAccount)
            .compactMap { account -> UpcomingCreditObligation? in
                let summary = summarize(account: account, transactions: transactions, referenceDate: referenceDate, calendar: calendar)
                guard summary.upcomingDueForBills > 0 else { return nil }
                return UpcomingCreditObligation(account: account, summary: summary)
            }
            .sorted { $0.dueDate < $1.dueDate }
    }
}
