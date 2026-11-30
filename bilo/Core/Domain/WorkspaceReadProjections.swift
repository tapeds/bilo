import Foundation
import SwiftData
import SwiftUI

enum ActivityKind: Equatable {
    case expense
    case creditCharge
    case creditPayment
    case income
    case transfer
    case reimbursement
}

struct ActivityEntry: Identifiable {
    let transaction: FinanceTransaction
    var id: PersistentIdentifier { transaction.persistentModelID }
    let title: String
    let category: String
    let account: String
    let date: Date
    let amount: Double
    let personalAmount: Double
    let currencyCode: String
    let kind: ActivityKind
    let countsTowardCashSpent: Bool
    let countsTowardCashIncome: Bool
    let symbol: String
    let tint: Color
    let isSplit: Bool
    let splitBadgeText: String?
    let splitIsSettled: Bool
    let creditTagText: String?
}

struct ActivityDayGroup: Identifiable {
    let date: Date
    let entries: [ActivityEntry]
    let dailyExpenses: Double
    var id: Date { date }
}

struct ActivityFeedProjection {
    static let allCategoriesFilter = "All categories"
    static let allAccountsFilter = "All accounts"

    let cycleMonth: CycleMonth
    let cycleStart: Date
    let nextCycle: Date
    let compactCycleTitle: String
    let categories: [String]
    let accounts: [String]
    let entries: [ActivityEntry]
    let dayGroups: [ActivityDayGroup]
    let spent: Double
    let received: Double
}

struct BillsCalendarProjection {
    let cycleMonth: CycleMonth
    let cycleStart: Date
    let cycleTitle: String
    let calendarDays: [Date?]
    let billCountsByDay: [Date: Int]
    let windowDays: Int
    let upcomingBills: [FinanceBill]
    let upcomingCredit: [UpcomingCreditObligation]
    let allCredit: [UpcomingCreditObligation]
    let selectedDayBills: [FinanceBill]
    let selectedDayCredit: [UpcomingCreditObligation]
    let visibleBills: [FinanceBill]
    let visibleCredit: [UpcomingCreditObligation]
    let totalUpcomingAmount: Int
    let totalUpcomingCount: Int
    private let categoryIconsByLowercasedName: [String: String]

    init(
        cycleMonth: CycleMonth,
        cycleStart: Date,
        cycleTitle: String,
        calendarDays: [Date?],
        billCountsByDay: [Date: Int],
        windowDays: Int,
        upcomingBills: [FinanceBill],
        upcomingCredit: [UpcomingCreditObligation],
        allCredit: [UpcomingCreditObligation],
        selectedDayBills: [FinanceBill],
        selectedDayCredit: [UpcomingCreditObligation],
        visibleBills: [FinanceBill],
        visibleCredit: [UpcomingCreditObligation],
        totalUpcomingAmount: Int,
        totalUpcomingCount: Int,
        categoryIconsByLowercasedName: [String: String]
    ) {
        self.cycleMonth = cycleMonth
        self.cycleStart = cycleStart
        self.cycleTitle = cycleTitle
        self.calendarDays = calendarDays
        self.billCountsByDay = billCountsByDay
        self.windowDays = windowDays
        self.upcomingBills = upcomingBills
        self.upcomingCredit = upcomingCredit
        self.allCredit = allCredit
        self.selectedDayBills = selectedDayBills
        self.selectedDayCredit = selectedDayCredit
        self.visibleBills = visibleBills
        self.visibleCredit = visibleCredit
        self.totalUpcomingAmount = totalUpcomingAmount
        self.totalUpcomingCount = totalUpcomingCount
        self.categoryIconsByLowercasedName = categoryIconsByLowercasedName
    }

    func symbolFor(category: String) -> String {
        if let matched = categoryIconsByLowercasedName[category.lowercased()] {
            return matched
        }
        let icon = CategoryStyle.fallbackIcon(forCategoryName: category)
        return icon == "tag.fill" ? "calendar.badge.clock" : icon
    }
}

struct TopCategorySummary {
    let name: String
    let amount: Int
    let icon: String
    let colorName: String?
    let percentage: Double
}

extension WorkspaceSnapshot {
    var topCategories: [TopCategorySummary] {
        guard spendingSummary.totalExpensesDouble > 0 else { return [] }
        let categoriesByName = Dictionary(categories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        return spendingSummary.spentByCategory.map { name, amount in
            let category = categoriesByName[name]
            return TopCategorySummary(
                name: name,
                amount: amount,
                icon: category?.icon ?? CategoryStyle.fallbackIcon(forCategoryName: name),
                colorName: category?.colorName,
                percentage: Double(amount) / spendingSummary.totalExpensesDouble
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    func activityFeed(
        for cycleDate: Date,
        categoryFilter: String = ActivityFeedProjection.allCategoriesFilter,
        accountFilter: String = ActivityFeedProjection.allAccountsFilter
    ) -> ActivityFeedProjection {
        let cycleMonth = FinanceMonthCycle.cycleMonth(containing: cycleDate, rule: cycleRule, calendar: calendar)
        let start = FinanceMonthCycle.startDate(for: cycleMonth, rule: cycleRule, calendar: calendar)
        let next = FinanceMonthCycle.nextStart(after: start, rule: cycleRule, calendar: calendar)
        let end = FinanceMonthCycle.end(after: start, rule: cycleRule, calendar: calendar)

        let startDateLabel = start.formatted(.dateTime.month(.abbreviated).day())
        let endDateLabel = end.formatted(.dateTime.month(.abbreviated).day())
        let startYear = calendar.component(.year, from: start)
        let endYear = calendar.component(.year, from: end)
        let compactTitle = startYear == endYear
            ? "\(startDateLabel) – \(endDateLabel) \(String(endYear))"
            : "\(startDateLabel) \(String(startYear)) – \(endDateLabel) \(String(endYear))"

        let categoriesByName = Dictionary(categories.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let splitsById = Dictionary(splits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let allEntries: [ActivityEntry] = transactions.map { transaction in
            let isInitialBalance = transaction.title == "Initial balance"
            let isBalanceAdjustment = transaction.title == "Balance adjustment"

            let kind: ActivityKind = switch transaction.type {
            case "Income": .income
            case "Transfer": .transfer
            case "Reimbursement": .reimbursement
            case "CreditPayment": .creditPayment
            default: transaction.isCreditCharge ? .creditCharge : .expense
            }
            let category = categoriesByName[transaction.categoryName]

            let symbol: String
            let tint: Color
            let displayCategory: String

            if isInitialBalance {
                symbol = "slider.horizontal.3"
                tint = Palette.muted
                displayCategory = "Initial balance"
            } else if isBalanceAdjustment {
                symbol = "slider.horizontal.3"
                tint = Palette.muted
                displayCategory = "Adjustment"
            } else if kind == .reimbursement {
                symbol = "person.2.fill"
                tint = Palette.green
                displayCategory = "Reimbursement"
            } else if kind == .creditPayment {
                symbol = "creditcard.fill"
                tint = Palette.accent
                displayCategory = "Credit payment"
            } else {
                symbol = category?.icon ?? "tag.fill"
                tint = CategoryStyle.color(named: category?.colorName, categoryName: transaction.categoryName)
                displayCategory = transaction.categoryName
            }

            let creditTagText: String? = kind == .creditCharge && transaction.isInstallment
                ? "\(transaction.effectiveInstallmentMonths)x"
                : nil

            let linkedSplit = transaction.splitId.flatMap { splitsById[$0] }
            let isSplit = (kind == .expense || kind == .creditCharge) && linkedSplit != nil
            let splitBadgeText: String?
            let splitIsSettled: Bool
            if let split = linkedSplit, (kind == .expense || kind == .creditCharge) {
                splitIsSettled = split.isFullySettled
                splitBadgeText = split.isFullySettled ? "Settled" : "\(split.unsettledParticipantCount) unpaid"
            } else {
                splitBadgeText = nil
                splitIsSettled = false
            }

            return ActivityEntry(
                transaction: transaction,
                title: transaction.title,
                category: displayCategory,
                account: transaction.accountName,
                date: transaction.date,
                amount: transaction.amount,
                personalAmount: transaction.effectivePersonalAmount,
                currencyCode: currencyCode,
                kind: kind,
                countsTowardCashSpent: transaction.isRegularExpense,
                countsTowardCashIncome: transaction.isRegularIncome,
                symbol: symbol,
                tint: tint,
                isSplit: isSplit,
                splitBadgeText: splitBadgeText,
                splitIsSettled: splitIsSettled,
                creditTagText: creditTagText
            )
        }

        let filtered = allEntries.filter { entry in
            entry.date >= start && entry.date < next
                && (categoryFilter == ActivityFeedProjection.allCategoriesFilter || entry.category == categoryFilter)
                && (accountFilter == ActivityFeedProjection.allAccountsFilter || entry.account == accountFilter)
        }
        .sorted { $0.date > $1.date }

        let spent = filtered.filter(\.countsTowardCashSpent).reduce(0.0) { $0 + $1.personalAmount }
        let received = filtered.filter(\.countsTowardCashIncome).reduce(0.0) { $0 + $1.amount }

        let groupedByDay = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.date) }
        let dayGroups = groupedByDay.keys.sorted(by: >).map { day in
            let dayEntries = groupedByDay[day] ?? []
            let dailyExpenses = dayEntries.filter(\.countsTowardCashSpent).reduce(0.0) { $0 + $1.personalAmount }
            return ActivityDayGroup(date: day, entries: dayEntries, dailyExpenses: dailyExpenses)
        }

        let categoryOptions = [ActivityFeedProjection.allCategoriesFilter]
            + Array(Set(transactions.map(\.categoryName).filter { !$0.isEmpty })).sorted()
        let accountOptions = [ActivityFeedProjection.allAccountsFilter]
            + Array(Set(transactions.map(\.accountName).filter { !$0.isEmpty })).sorted()

        return ActivityFeedProjection(
            cycleMonth: cycleMonth,
            cycleStart: start,
            nextCycle: next,
            compactCycleTitle: compactTitle,
            categories: categoryOptions,
            accounts: accountOptions,
            entries: filtered,
            dayGroups: dayGroups,
            spent: spent,
            received: received
        )
    }

    func billsCalendar(
        for displayedCycleDate: Date,
        windowDays: Int,
        selectedDate: Date?
    ) -> BillsCalendarProjection {
        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2

        let cycleMonth = FinanceMonthCycle.cycleMonth(containing: displayedCycleDate, rule: cycleRule, calendar: mondayCalendar)
        let cycleStart = FinanceMonthCycle.startDate(for: cycleMonth, rule: cycleRule, calendar: mondayCalendar)
        let nextCycle = FinanceMonthCycle.nextStart(after: cycleStart, rule: cycleRule, calendar: mondayCalendar)
        let cycleLength = mondayCalendar.dateComponents([.day], from: cycleStart, to: nextCycle).day ?? 0
        let weekday = mondayCalendar.component(.weekday, from: cycleStart)
        let leadingDays = (weekday - mondayCalendar.firstWeekday + 7) % 7
        let dates = (0..<cycleLength)
            .compactMap { mondayCalendar.date(byAdding: .day, value: $0, to: cycleStart) }
            .map(Optional.some)
        let cells = Array(repeating: nil, count: leadingDays) + dates
        let trailingDays = (7 - cells.count % 7) % 7
        let calendarDays = cells + Array(repeating: nil, count: trailingDays)

        let obligations = upcomingObligations(windowDays: windowDays)

        var countsByDay: [Date: Int] = [:]
        for bill in bills {
            countsByDay[calendar.startOfDay(for: bill.dueDate), default: 0] += 1
        }
        for obligation in obligations.allCredit {
            countsByDay[calendar.startOfDay(for: obligation.dueDate), default: 0] += 1
        }

        let selectedDayBills: [FinanceBill]
        let selectedDayCredit: [UpcomingCreditObligation]
        if let selectedDate {
            selectedDayBills = bills.filter { calendar.isDate($0.dueDate, inSameDayAs: selectedDate) }
            selectedDayCredit = obligations.allCredit.filter { calendar.isDate($0.dueDate, inSameDayAs: selectedDate) }
        } else {
            selectedDayBills = []
            selectedDayCredit = []
        }

        let iconsByName = Dictionary(
            categories.map { ($0.name.lowercased(), $0.icon) },
            uniquingKeysWith: { first, _ in first }
        )

        return BillsCalendarProjection(
            cycleMonth: cycleMonth,
            cycleStart: cycleStart,
            cycleTitle: FinanceMonthCycle.title(for: cycleStart, rule: cycleRule, calendar: mondayCalendar),
            calendarDays: calendarDays,
            billCountsByDay: countsByDay,
            windowDays: obligations.windowDays,
            upcomingBills: obligations.upcomingBills,
            upcomingCredit: obligations.upcomingCredit,
            allCredit: obligations.allCredit,
            selectedDayBills: selectedDayBills,
            selectedDayCredit: selectedDayCredit,
            visibleBills: selectedDate == nil ? obligations.upcomingBills : selectedDayBills,
            visibleCredit: selectedDate == nil ? obligations.upcomingCredit : selectedDayCredit,
            totalUpcomingAmount: obligations.totalAmount,
            totalUpcomingCount: obligations.count,
            categoryIconsByLowercasedName: iconsByName
        )
    }
}
