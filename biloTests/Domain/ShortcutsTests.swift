import Testing
@testable import bilo
import Foundation
import AppIntents

@MainActor
struct ShortcutsTests {
    @Test func logTransactionIntentIsConfiguredToOpenApp() {
        #expect(LogTransactionIntent.openAppWhenRun)
        #expect(String(localized: LogTransactionIntent.title) == "Log Transaction")
    }

    @Test func performingIntentUpdatesAppStateAndPostsNotification() async throws {
        let appState = AppState.shared
        appState.showingAddTransaction = false

        var notificationReceived = false
        let observer = NotificationCenter.default.addObserver(
            forName: .openAddTransactionSheet,
            object: nil,
            queue: .main
        ) { _ in
            notificationReceived = true
        }

        let intent = LogTransactionIntent()
        _ = try await intent.perform()

        #expect(appState.showingAddTransaction)
        #expect(notificationReceived)

        NotificationCenter.default.removeObserver(observer)
        appState.showingAddTransaction = false
    }

    @Test func biloAppShortcutsRegistersLogTransaction() {
        let shortcuts = BiloShortcuts.appShortcuts
        #expect(shortcuts.count == 1)
        #expect(shortcuts.first != nil)
    }
}
