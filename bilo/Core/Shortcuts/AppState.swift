import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var showingAddTransaction: Bool = false

    private init() {}

    func openAddTransaction() {
        showingAddTransaction = true
        NotificationCenter.default.post(name: .openAddTransactionSheet, object: nil)
    }
}

extension Notification.Name {
    static let openAddTransactionSheet = Notification.Name("bilo.openAddTransactionSheet")
}
