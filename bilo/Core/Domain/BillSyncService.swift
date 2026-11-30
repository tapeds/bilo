import Foundation
import SwiftData

enum UpcomingBillsWindow {
    static let storageKey = "upcomingBillsWindowDays"
    static let defaultDays = 7
    static let presetOptions = [7, 14, 30]

    static func normalizedDays(_ days: Int) -> Int {
        presetOptions.contains(days) ? days : defaultDays
    }

    static func filter(
        _ bills: [FinanceBill],
        days: Int,
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [FinanceBill] {
        let clampedDays = max(days, 1)
        let start = calendar.startOfDay(for: referenceDate)
        guard let end = calendar.date(byAdding: .day, value: clampedDays, to: start) else {
            return []
        }
        return bills.filter { bill in
            let due = calendar.startOfDay(for: bill.dueDate)
            return due >= start && due < end
        }.sorted { $0.dueDate < $1.dueDate }
    }

    static func earliestUpcoming(
        from bills: [FinanceBill],
        relativeTo referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> FinanceBill? {
        let start = calendar.startOfDay(for: referenceDate)
        return bills
            .filter { calendar.startOfDay(for: $0.dueDate) >= start }
            .min { $0.dueDate < $1.dueDate }
    }
}

struct BillSyncService {
    @MainActor
    static func syncDueBills(modelContext: ModelContext) {
        FinanceLedger(modelContext: modelContext).syncDueBills()
    }
}
