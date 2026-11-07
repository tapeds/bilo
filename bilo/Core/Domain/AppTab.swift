enum AppTab: String, CaseIterable {
    case overview = "Overview"
    case activity = "Activity"
    case bills = "Bills"
    case accounts = "Accounts"

    var icon: String {
        switch self {
        case .overview: "square.grid.2x2.fill"
        case .activity: "arrow.left.arrow.right"
        case .bills: "calendar"
        case .accounts: "creditcard"
        }
    }
}
