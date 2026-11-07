import Testing
@testable import bilo
import Foundation

struct TodayWidgetTests {
    @Test func snapshotDefaultInitialization() {
        let snapshot = TodayWidgetSnapshot(
            spentToday: 150_000,
            safePerDay: 300_000,
            currencyCode: "IDR"
        )

        #expect(snapshot.spentToday == 150_000)
        #expect(snapshot.safePerDay == 300_000)
        #expect(snapshot.currencyCode == "IDR")
    }

    @Test func snapshotCodableRoundtrip() throws {
        let wsId = UUID()
        let original = TodayWidgetSnapshot(
            spentToday: 240_000,
            safePerDay: 400_000,
            currencyCode: "IDR",
            date: Date(timeIntervalSince1970: 1700000000),
            workspaceColorName: "rose",
            workspaceId: wsId
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TodayWidgetSnapshot.self, from: data)

        #expect(decoded.spentToday == original.spentToday)
        #expect(decoded.safePerDay == original.safePerDay)
        #expect(decoded.currencyCode == original.currencyCode)
        #expect(decoded.date == original.date)
        #expect(decoded.workspaceColorName == original.workspaceColorName)
        #expect(decoded.workspaceId == original.workspaceId)
    }

    @Test func formatterFormatsCurrencyAndNumbers() {
        #expect(TodayWidgetFormatter.formatCompactCurrency(0, code: "IDR") == "Rp 0")
        #expect(TodayWidgetFormatter.formatCompactCurrency(850, code: "USD") == "$ 850")
        #expect(TodayWidgetFormatter.formatCompactCurrency(15_000, code: "IDR") == "Rp 15k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(340_000, code: "IDR") == "Rp 340k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(1_500_000, code: "IDR") == "Rp 1.5m")
        #expect(TodayWidgetFormatter.formatCompactCurrency(25_000_000, code: "IDR") == "Rp 25m")
        #expect(TodayWidgetFormatter.formatCompactCurrency(2_500_000_000, code: "IDR") == "Rp 2.5b")
    }

    @Test func formatterHandlesNegativeNumbers() {
        #expect(TodayWidgetFormatter.formatCompactCurrency(-50_000, code: "IDR") == "−Rp 50k")
        #expect(TodayWidgetFormatter.formatCompactCurrency(-1_200_000, code: "USD") == "−$ 1.2m")
    }

    @Test func pacePercentageCalculations() {
        let underSnapshot = TodayWidgetSnapshot(spentToday: 340_000, safePerDay: 500_000)
        let underPercentage = Int(round((underSnapshot.spentToday / underSnapshot.safePerDay) * 100))
        #expect(underPercentage == 68)

        let overSnapshot = TodayWidgetSnapshot(spentToday: 650_000, safePerDay: 500_000)
        let overPercentage = Int(round((overSnapshot.spentToday / overSnapshot.safePerDay) * 100))
        #expect(overPercentage == 130)

        let zeroSnapshot = TodayWidgetSnapshot(spentToday: 0, safePerDay: 500_000)
        let zeroPercentage = Int(round((zeroSnapshot.spentToday / zeroSnapshot.safePerDay) * 100))
        #expect(zeroPercentage == 0)
    }

    @Test func dataManagerUpdatesSnapshotFromModels() {
        let transactions = [
            FinanceTransaction(
                title: "Morning Coffee",
                amount: 35_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food & Drinks",
                date: .now
            ),
            FinanceTransaction(
                title: "Lunch Bento",
                amount: 65_000,
                type: "Expense",
                accountName: "Cash",
                categoryName: "Food & Drinks",
                date: .now
            ),
            FinanceTransaction(
                title: "Salary",
                amount: 10_000_000,
                type: "Income",
                accountName: "Savings",
                categoryName: "Income",
                date: .now
            )
        ]

        let categories = [
            FinanceCategory(name: "Food & Drinks", icon: "fork.knife", budget: 3_000_000),
            FinanceCategory(name: "Transport", icon: "car.fill", budget: 1_000_000)
        ]

        let preferences = FinancePreferences(cycleStartDay: 1, currencyCode: "IDR")

        TodayWidgetDataManager.shared.update(
            transactions: transactions,
            categories: categories,
            preferences: preferences
        )

        let loaded = TodayWidgetDataManager.shared.loadSnapshot()
        #expect(loaded.spentToday == 100_000)
        #expect(loaded.currencyCode == "IDR")
        #expect(loaded.safePerDay > 0)
    }
}
