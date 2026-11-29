import Foundation

public extension Double {
    /// Canonical nearest-integer rounding for currency totals, balances, and split shares.
    var roundedInt: Int {
        Int(rounded())
    }
}

public extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}

public enum FinanceMath {
    /// Conservative daily allowance (floored integer division) so daily targets never round up past remaining budget.
    public static func dailyAllowance(budget: Int, baselineExpenses: Int, daysRemaining: Int) -> Int {
        max(budget - baselineExpenses, 0) / max(daysRemaining, 1)
    }

    public static func percentageInt(_ part: Int, of total: Int) -> Int {
        guard total > 0 else { return 0 }
        return (Double(part) / Double(total) * 100.0).roundedInt
    }

    public static func percentageInt(_ part: Double, of total: Double) -> Int {
        guard total > 0 else { return 0 }
        return ((part / total) * 100.0).roundedInt
    }

    public static func progressFraction(_ value: Double, of total: Double) -> Double {
        guard total > 0 else { return value > 0 ? 1.0 : 0.0 }
        return (value / total).clamped(to: 0.0...1.0)
    }

    public static func progressFraction(_ value: Int, of total: Int) -> Double {
        progressFraction(Double(value), of: Double(total))
    }
}
