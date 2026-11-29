import Foundation

struct BudgetShiftCalculator {
    /// Returns the net budget adjustment (incoming shifts minus outgoing shifts) for a category in a given cycle.
    static func netAdjustment(
        for categoryName: String,
        shifts: [BudgetShift],
        cycleStartDate: Date,
        cycleEndDate: Date? = nil,
        calendar: Calendar = .current
    ) -> Int {
        let normalizedStart = calendar.startOfDay(for: cycleStartDate)
        let normalizedEnd = cycleEndDate.map { calendar.startOfDay(for: $0) }
        var net = 0
        for shift in shifts {
            let matchesCycle: Bool
            if let normalizedEnd {
                let shiftDay = calendar.startOfDay(for: shift.cycleStartDate)
                matchesCycle = shiftDay >= normalizedStart && shiftDay < normalizedEnd
            } else {
                matchesCycle = calendar.isDate(shift.cycleStartDate, inSameDayAs: cycleStartDate)
            }
            guard matchesCycle else { continue }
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
        cycleEndDate: Date? = nil,
        calendar: Calendar = .current
    ) -> Int {
        let adjustment = netAdjustment(
            for: category.name,
            shifts: shifts,
            cycleStartDate: cycleStartDate,
            cycleEndDate: cycleEndDate,
            calendar: calendar
        )
        return max(category.budget + adjustment, 0)
    }
}
