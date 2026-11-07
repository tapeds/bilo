//
//  FinanceModelTests.swift
//  biloTests
//

import Testing
@testable import bilo
import Foundation

struct FinanceModelTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func financeModelsKeepTheirSuppliedValues() {
        let timestamp = date(2025, 4, 5)
        let category = FinanceCategory(name: "Food", icon: "fork.knife", budget: 250_000)
        let account = FinanceAccount(name: "Wallet", kind: "E-wallet", balance: 400_000)
        let preferences = FinancePreferences(cycleStartDay: 15, currencyCode: "JPY")
        let transaction = FinanceTransaction(
            title: "Lunch", amount: 12_500, type: "Expense", accountName: "Wallet",
            categoryName: "Food", note: "Team lunch", date: timestamp, isRecurring: true, isSplit: true
        )

        #expect(category.name == "Food")
        #expect(category.icon == "fork.knife")
        #expect(category.budget == 250_000)
        #expect(account.name == "Wallet")
        #expect(account.kind == "E-wallet")
        #expect(account.balance == 400_000)
        #expect(preferences.cycleStartDay == 15)
        #expect(preferences.currencyCode == "JPY")
        #expect(transaction.title == "Lunch")
        #expect(transaction.amount == 12_500)
        #expect(transaction.type == "Expense")
        #expect(transaction.accountName == "Wallet")
        #expect(transaction.categoryName == "Food")
        #expect(transaction.note == "Team lunch")
        #expect(transaction.date == timestamp)
        #expect(transaction.isRecurring)
        #expect(transaction.isSplit)
    }
}
