import Foundation
import SwiftData

@Model
final class FinancePreferences {
    var cycleStartDay: Int
    var currencyCode: String

    init(cycleStartDay: Int = 1, currencyCode: String = "IDR") {
        self.cycleStartDay = cycleStartDay
        self.currencyCode = currencyCode
    }
}
