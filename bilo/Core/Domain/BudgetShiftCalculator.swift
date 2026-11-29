import Foundation

struct BudgetShiftCalculator {
    /// Returns the net budget adjustment (incoming shifts minus outgoing shifts) for a category in a given cycle.
    static func netAdjustment(
        for categoryName: String,
        shifts: [BudgetShift],
        cycleStartDate: Date,
        calendar: Calendar = .current
    ) -> Int {
        var net = 0
        for shift in shifts where calendar.isDate(shift.cycleStartDate, inSameDayAs: cycleStartDate) {
            if shift.toCategoryName == categoryName {
                net += shift.amount
            }
            if shift.fromCategoryName == categoryName {
                net -= shift.amount
            }
        }
        return net
    }

    /// Returns the effective cycle budget for a category: base budget + net shifts.
    static func effectiveBudget(
        for category: FinanceCategory,
        shifts: [BudgetShift],
        cycleStartDate: Date,
        calendar: Calendar = .current
    ) -> Int {
        let adjustment = netAdjustment(for: category.name, shifts: shifts, cycleStartDate: cycleStartDate, calendar: calendar)
        return max(category.budget + adjustment, 0)
    }
}
