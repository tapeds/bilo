import Foundation
import SwiftData
import UserNotifications

/// Pure value representation of a scheduled credit due reminder.
struct ScheduledCreditNotification: Equatable {
    let id: String
    let title: String
    let body: String
    let triggerComponents: DateComponents
}

/// Adapter seam for scheduling local credit due notifications (live `UNUserNotificationCenter` or in-memory test fake).
protocol CreditNotificationScheduling {
    func pendingRequestIdentifiers(completion: @escaping ([String]) -> Void)
    func removePendingRequests(withIdentifiers identifiers: [String])
    func add(_ notification: ScheduledCreditNotification)
}

/// Live adapter backed by `UNUserNotificationCenter.current()`.
struct LiveCreditNotificationAdapter: CreditNotificationScheduling {
    func pendingRequestIdentifiers(completion: @escaping ([String]) -> Void) {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            completion(requests.map(\.identifier))
        }
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func add(_ notification: ScheduledCreditNotification) {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: notification.triggerComponents, repeats: false)
        let request = UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
}

enum CreditNotificationManager {
    static let identifierPrefix = "bilo.credit."

    static func requestPermissionIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        }
    }

    static func rescheduleReminders(
        from modelContext: ModelContext,
        referenceDate: Date = .now,
        calendar: Calendar = .current,
        scheduler: CreditNotificationScheduling = LiveCreditNotificationAdapter()
    ) {
        let accounts = (try? modelContext.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let transactions = (try? modelContext.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let preferences = (try? modelContext.fetch(FetchDescriptor<FinancePreferences>()))?.first
        let workspaces = (try? modelContext.fetch(FetchDescriptor<FinanceWorkspace>())) ?? []

        rescheduleReminders(
            accounts: accounts,
            transactions: transactions,
            workspaces: workspaces,
            preferences: preferences,
            referenceDate: referenceDate,
            calendar: calendar,
            scheduler: scheduler
        )
    }

    static func rescheduleReminders(
        accounts: [FinanceAccount],
        transactions: [FinanceTransaction],
        workspaces: [FinanceWorkspace],
        preferences: FinancePreferences?,
        referenceDate: Date = .now,
        calendar: Calendar = .current,
        scheduler: CreditNotificationScheduling = LiveCreditNotificationAdapter()
    ) {
        let creditAccounts = accounts.filter(\.isCreditAccount)

        scheduler.pendingRequestIdentifiers { pendingIds in
            let staleIds = pendingIds.filter { $0.hasPrefix(identifierPrefix) }
            if !staleIds.isEmpty {
                scheduler.removePendingRequests(withIdentifiers: staleIds)
            }

            guard !creditAccounts.isEmpty else { return }

            for account in creditAccounts {
                let ws = workspaces.first { $0.id == account.workspaceId }
                let scopedTxs = transactions.filter { ws?.matches(workspaceId: $0.workspaceId) ?? ($0.workspaceId == account.workspaceId) }
                let summary = CreditAccountCalculator.summarize(
                    account: account,
                    transactions: scopedTxs,
                    referenceDate: referenceDate,
                    calendar: calendar
                )
                let dueAmount = summary.upcomingDueForBills
                guard dueAmount > 0 else { continue }

                let currencyCode = WorkspaceManager.resolvedCurrency(workspace: ws, preferences: preferences)
                let formattedAmount = MoneyFormatter.formatCurrency(dueAmount, code: currencyCode)
                let dueDateText = summary.nextDueDate.formatted(.dateTime.month(.abbreviated).day())
                let safeName = account.name.replacingOccurrences(of: " ", with: "_")

                // Schedule daily reminders from 7 days before due date through the due date at 09:00
                for daysBefore in stride(from: 7, through: 0, by: -1) {
                    guard let targetDay = calendar.date(byAdding: .day, value: -daysBefore, to: summary.nextDueDate) else {
                        continue
                    }
                    let title: String
                    let body: String
                    switch daysBefore {
                    case 0:
                        title = "\(account.name) due today"
                        body = "\(formattedAmount) payment is due today."
                    case 1:
                        title = "\(account.name) due tomorrow"
                        body = "\(formattedAmount) is due tomorrow (\(dueDateText))."
                    default:
                        title = "\(account.name) due in \(daysBefore) days"
                        body = "\(formattedAmount) is due on \(dueDateText)."
                    }

                    var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
                    comps.hour = 9
                    comps.minute = 0
                    guard let fireDate = calendar.date(from: comps), fireDate > referenceDate else { continue }

                    scheduler.add(
                        ScheduledCreditNotification(
                            id: "\(identifierPrefix)\(safeName).\(daysBefore)d",
                            title: title,
                            body: body,
                            triggerComponents: comps
                        )
                    )
                }
            }
        }
    }
}
