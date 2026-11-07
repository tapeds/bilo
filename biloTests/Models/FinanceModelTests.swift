import Testing
@testable import bilo
import Foundation
import SwiftData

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
        let category = FinanceCategory(name: "Food", icon: "fork.knife", budget: 250_000, colorName: "coral")
        let account = FinanceAccount(name: "Wallet", kind: "E-wallet", balance: 400_000, colorName: "sky")
        let preferences = FinancePreferences(cycleStartDay: 15, currencyCode: "JPY")
        let transaction = FinanceTransaction(
            title: "Lunch", amount: 12_500, type: "Expense", accountName: "Wallet",
            categoryName: "Food", note: "Team lunch", date: timestamp, isRecurring: true, isSplit: true
        )

        #expect(category.name == "Food")
        #expect(category.icon == "fork.knife")
        #expect(category.budget == 250_000)
        #expect(category.colorName == "coral")

        #expect(account.name == "Wallet")
        #expect(account.kind == "E-wallet")
        #expect(account.balance == 400_000)
        #expect(account.colorName == "sky")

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

    @Test func modelDefaultsAreAccurate() {
        let category = FinanceCategory(name: "Shopping", icon: "bag.fill")
        #expect(category.budget == 0)
        #expect(category.colorName == "mint")

        let account = FinanceAccount(name: "Bank BCA", kind: "Bank")
        #expect(account.balance == 0)
        #expect(account.colorName == nil)

        let bill = FinanceBill(title: "Internet", amount: 350_000)
        #expect(bill.frequency == "Monthly")
        #expect(bill.categoryName == "")
        #expect(bill.accountName == "")

        let transaction = FinanceTransaction(
            title: "Salary",
            amount: 5_000_000,
            type: "Income",
            accountName: "Bank BCA",
            categoryName: "Salary"
        )
        #expect(transaction.note == "")
        #expect(!transaction.isRecurring)
        #expect(!transaction.isSplit)
    }

    @Test func schemaV1ContainsAllCoreModels() {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let entityNames = schema.entities.map(\.name)
        #expect(entityNames.contains("FinanceCategory"))
        #expect(entityNames.contains("FinanceAccount"))
        #expect(entityNames.contains("FinancePreferences"))
        #expect(entityNames.contains("FinanceTransaction"))
        #expect(entityNames.contains("FinanceBill"))
        #expect(entityNames.contains("FinanceWorkspace"))
    }

    @Test func financeWorkspaceDefaultsAreAccurate() {
        let workspace = FinanceWorkspace.makeDefault(currencyCode: "IDR")
        #expect(workspace.name == "Default")
        #expect(workspace.icon == "square.grid.2x2.fill")
        #expect(workspace.colorName == "mint")
        #expect(workspace.currencyCode == "IDR")
        #expect(workspace.isDefault)
    }
}
