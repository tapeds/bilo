import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var showingAddTransaction: Bool = false

    private init() {}

    func openAddTransaction() {
        showingAddTransaction = true
    }
}
