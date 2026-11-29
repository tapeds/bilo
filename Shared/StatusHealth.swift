import SwiftUI

public enum BudgetHealth: Equatable, Sendable {
    case healthy       // green: total committed <= budget and no categories over 100%
    case categoryOver  // yellow: total committed <= budget, but 1+ categories exceeded 100%
    case overBudget    // coral: total committed (spent + upcoming bills) > budget

    public var color: Color {
        switch self {
        case .healthy: return Palette.green
        case .categoryOver: return Palette.yellow
        case .overBudget: return Palette.coral
        }
    }

    public static func evaluate(
        spent: Int,
        upcomingBills: Int,
        budgetLimit: Int,
        overBudgetCategoryCount: Int
    ) -> BudgetHealth {
        guard budgetLimit > 0 else { return .healthy }
        if spent + upcomingBills > budgetLimit {
            return .overBudget
        }
        if overBudgetCategoryCount > 0 {
            return .categoryOver
        }
        return .healthy
    }
}

public enum SafeToSpendStatus: Equatable, Sendable {
    case noBudget
    case exhausted
    case overToday(overAmount: Int)
    case atLimit
    case tight(leftToday: Int)
    case onTrack(leftToday: Int)

    public var color: Color {
        switch self {
        case .noBudget: return Palette.muted
        case .exhausted, .overToday: return Palette.coral
        case .atLimit, .tight: return Palette.yellow
        case .onTrack: return Palette.green
        }
    }

    public var icon: String {
        switch self {
        case .noBudget: return "minus"
        case .exhausted, .overToday: return "exclamationmark.circle"
        case .atLimit, .tight: return "minus.circle"
        case .onTrack: return "checkmark.circle"
        }
    }

    public func label(currencyCode: String) -> String {
        switch self {
        case .noBudget:
            return "No budget set"
        case .exhausted:
            return "Budget exhausted"
        case .overToday(let over):
            return "\(MoneyFormatter.formatCompactCurrency(over, code: currencyCode)) over today"
        case .atLimit:
            return "Daily limit reached"
        case .tight(let left), .onTrack(let left):
            return "\(MoneyFormatter.formatCompactCurrency(left, code: currencyCode)) left today"
        }
    }

    public static func evaluate(
        totalBudget: Int,
        safePerDay: Int,
        spentToday: Int,
        remainingBudget: Int? = nil
    ) -> SafeToSpendStatus {
        guard totalBudget > 0 else { return .noBudget }
        if safePerDay <= 0 {
            return spentToday > 0 ? .overToday(overAmount: spentToday) : .exhausted
        }
        if spentToday > safePerDay {
            return .overToday(overAmount: spentToday - safePerDay)
        }
        if spentToday == safePerDay {
            return .atLimit
        }
        let leftToday = max(safePerDay - spentToday, 0)
        if let remainingBudget, remainingBudget <= 0 {
            return .exhausted
        }
        if let remainingBudget, remainingBudget < safePerDay {
            return .tight(leftToday: leftToday)
        }
        return .onTrack(leftToday: leftToday)
    }

    /// Lightweight variant for the Today widget where totalBudget may not be set.
    public static func evaluateWidget(spentToday: Double, safePerDay: Double) -> SafeToSpendStatus {
        let spent = spentToday.roundedInt
        let safe = safePerDay.roundedInt
        if safe <= 0 {
            return spent > 0 ? .overToday(overAmount: spent) : .noBudget
        }
        if spent > safe {
            return .overToday(overAmount: spent - safe)
        }
        if spent == safe {
            return .atLimit
        }
        return .onTrack(leftToday: max(safe - spent, 0))
    }
}

public enum SemanticTone {
    public static func signedColor(for value: Int) -> Color {
        if value > 0 { return Palette.green }
        if value < 0 { return Palette.coral }
        return Palette.muted
    }

    public static func signedColor(for value: Double) -> Color {
        if value > 0 { return Palette.green }
        if value < 0 { return Palette.coral }
        return Palette.muted
    }
}
