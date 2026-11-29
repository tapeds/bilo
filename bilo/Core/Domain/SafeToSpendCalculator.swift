import Foundation

struct CycleSpendingSummary {
    let cycleTransactions: [FinanceTransaction]
    let expenseTransactions: [FinanceTransaction]
    let totalExpensesDouble: Double
    let totalExpenses: Int
    let totalIncome: Int
    let netFlow: Int
    let spentByCategory: [String: Int]

    static func compute(
        transactions: [FinanceTransaction],
        cycleStart: Date,
        cycleEnd: Date
    ) -> CycleSpendingSummary {
        var cycleTxs: [FinanceTransaction] = []
        var expenseTxs: [FinanceTransaction] = []
        var expensesTotal = 0.0
        var incomeTotal = 0.0
        var byCategoryRaw: [String: Double] = [:]

        for tx in transactions where tx.date >= cycleStart && tx.date < cycleEnd {
            cycleTxs.append(tx)
            if tx.isRegularExpense {
                let personal = tx.effectivePersonalAmount
                expensesTotal += personal
                expenseTxs.append(tx)
                for (catName, catAmount) in tx.categoryExpenseContributions {
                    byCategoryRaw[catName, default: 0] += catAmount
                }
            } else if tx.isRegularIncome {
                incomeTotal += tx.amount
            }
        }

        let expenses = expensesTotal.roundedInt
        let income = incomeTotal.roundedInt
        let spentByCategory = byCategoryRaw.mapValues(\.roundedInt)

        return CycleSpendingSummary(
            cycleTransactions: cycleTxs,
            expenseTransactions: expenseTxs,
            totalExpensesDouble: expensesTotal,
            totalExpenses: expenses,
            totalIncome: income,
            netFlow: income - expenses,
            spentByCategory: spentByCategory
        )
    }
}

struct CategorySafeToSpendMetrics: Equatable {
    let name: String
    let icon: String
    let colorName: String?
    let safePerDay: Int
    let remainingBudget: Int
    let totalBudget: Int
    let spentTodayDouble: Double
    var spentToday: Int { spentTodayDouble.roundedInt }
}

struct SafeToSpendResult {
    let safePerDay: Int
    let dailyAverage: Int
    let totalBudget: Int
    let spentTodayDouble: Double
    let baselineExpenses: Int
    let daysRemaining: Int
    let hasTrackedCategories: Bool
    let trackedCategoryNames: Set<String>
    let categoryMetrics: [CategorySafeToSpendMetrics]

    var spentToday: Int { spentTodayDouble.roundedInt }

    var trackedWidgetSpends: [TodayCategorySpend]? {
        guard hasTrackedCategories else { return nil }
        return categoryMetrics.map {
            TodayCategorySpend(
                name: $0.name,
                icon: $0.icon,
                colorName: $0.colorName,
                spentToday: $0.spentTodayDouble,
                budget: $0.totalBudget
            )
        }
    }
}

enum SafeToSpendCalculator {
    static func compute(
        transactions: [FinanceTransaction],
        categories: [FinanceCategory],
        shifts: [BudgetShift],
        cycleProgress: CycleProgress,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> SafeToSpendResult {
        let start = cycleProgress.start
        let next = cycleProgress.nextStart
        let daysLeft = cycleProgress.daysRemainingInclusive
        let elapsed = cycleProgress.elapsedDays

        let effectiveBudgetFor: (FinanceCategory) -> Int = { cat in
            BudgetShiftCalculator.effectiveBudget(
                for: cat,
                shifts: shifts,
                cycleStartDate: start,
                cycleEndDate: next,
                calendar: calendar
            )
        }

        var allCycleExpenses = 0.0
        var allTodayExpenses = 0.0
        var cycleExpenseList: [FinanceTransaction] = []

        for tx in transactions where tx.isRegularExpense {
            let personal = tx.effectivePersonalAmount
            let inCycle = tx.date >= start && tx.date < next
            if inCycle {
                allCycleExpenses += personal
                cycleExpenseList.append(tx)
            }
            if calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                allTodayExpenses += personal
            }
        }

        let trackedCategories = categories.filter { $0.trackInSafeToSpend && effectiveBudgetFor($0) > 0 }
        let hasTracked = !trackedCategories.isEmpty
        let trackedNames = Set(trackedCategories.map(\.name))

        var categoryMetrics: [CategorySafeToSpendMetrics] = []
        var trackedTodayTotal = 0.0
        var trackedCycleTotal = 0.0

        for cat in trackedCategories {
            var catCycleSpent = 0.0
            var catSpentToday = 0.0
            for tx in cycleExpenseList {
                guard let contribution = tx.categoryExpenseContributions[cat.name], contribution > 0 else { continue }
                catCycleSpent += contribution
                if calendar.isDate(tx.date, inSameDayAs: referenceDate) {
                    catSpentToday += contribution
                }
            }
            trackedTodayTotal += catSpentToday
            trackedCycleTotal += catCycleSpent

            let catBudget = effectiveBudgetFor(cat)
            let catBaseline = max(catCycleSpent - catSpentToday, 0.0).roundedInt
            let catSafeDaily = FinanceMath.dailyAllowance(
                budget: catBudget,
                baselineExpenses: catBaseline,
                daysRemaining: daysLeft
            )
            let catRemaining = max(catBudget - catCycleSpent.roundedInt, 0)

            categoryMetrics.append(
                CategorySafeToSpendMetrics(
                    name: cat.name,
                    icon: cat.icon,
                    colorName: cat.colorName,
                    safePerDay: catSafeDaily,
                    remainingBudget: catRemaining,
                    totalBudget: catBudget,
                    spentTodayDouble: catSpentToday
                )
            )
        }

        let effectiveBudget: Int
        let effectiveBaseline: Int
        let effectiveSpentToday: Double
        let effectiveDailyAvg: Int

        if hasTracked {
            effectiveBudget = categoryMetrics.reduce(0) { $0 + $1.totalBudget }
            effectiveBaseline = max(trackedCycleTotal - trackedTodayTotal, 0.0).roundedInt
            effectiveSpentToday = trackedTodayTotal
            effectiveDailyAvg = trackedCycleTotal.roundedInt / elapsed
        } else {
            effectiveBudget = categories.reduce(0) { $0 + effectiveBudgetFor($1) }
            effectiveBaseline = max(allCycleExpenses - allTodayExpenses, 0.0).roundedInt
            effectiveSpentToday = allTodayExpenses
            effectiveDailyAvg = allCycleExpenses.roundedInt / elapsed
        }

        let safePerDay = FinanceMath.dailyAllowance(
            budget: effectiveBudget,
            baselineExpenses: effectiveBaseline,
            daysRemaining: daysLeft
        )

        return SafeToSpendResult(
            safePerDay: safePerDay,
            dailyAverage: effectiveDailyAvg,
            totalBudget: effectiveBudget,
            spentTodayDouble: effectiveSpentToday,
            baselineExpenses: effectiveBaseline,
            daysRemaining: daysLeft,
            hasTrackedCategories: hasTracked,
            trackedCategoryNames: trackedNames,
            categoryMetrics: categoryMetrics
        )
    }
}
