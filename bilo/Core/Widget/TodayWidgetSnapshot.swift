import Foundation
import WidgetKit

public struct TodayWidgetSnapshot: Codable, Equatable, Sendable {
    public var spentToday: Double
    public var safePerDay: Double
    public var currencyCode: String
    public var date: Date
    public var workspaceColorName: String?
    public var workspaceId: UUID?

    public init(
        spentToday: Double = 0,
        safePerDay: Double = 0,
        currencyCode: String = "IDR",
        date: Date = .now,
        workspaceColorName: String? = nil,
        workspaceId: UUID? = nil
    ) {
        self.spentToday = spentToday
        self.safePerDay = safePerDay
        self.currencyCode = currencyCode
        self.date = date
        self.workspaceColorName = workspaceColorName
        self.workspaceId = workspaceId
    }

    public static let placeholder = TodayWidgetSnapshot(
        spentToday: 340_000,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
    )

    public static let zeroState = TodayWidgetSnapshot(
        spentToday: 0,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
    )

    public static let overBudget = TodayWidgetSnapshot(
        spentToday: 650_000,
        safePerDay: 500_000,
        currencyCode: "IDR",
        date: .now
    )
}

public enum TodayWidgetFormatter {
    public static func currencySymbol(for code: String) -> String {
        switch code.uppercased() {
        case "IDR": return "Rp"
        case "JPY": return "¥"
        case "EUR": return "€"
        case "GBP": return "£"
        default: return "$"
        }
    }

    public static func formatCompactNumber(_ value: Int) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "−" : ""
        if absVal >= 1_000_000_000 {
            let formatted = String(format: absVal < 10_000_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)b"
        } else if absVal >= 1_000_000 {
            let formatted = String(format: absVal < 10_000_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)m"
        } else if absVal >= 1_000 {
            let formatted = String(format: absVal < 100_000 ? "%.1f" : "%.0f", Double(absVal) / 1_000.0)
                .replacingOccurrences(of: ".0", with: "")
            return "\(sign)\(formatted)k"
        } else {
            return "\(sign)\(absVal)"
        }
    }

    public static func formatCompactCurrency(_ value: Int, code: String) -> String {
        let sign = value < 0 ? "−" : ""
        let symbol = currencySymbol(for: code)
        let absFormatted = formatCompactNumber(abs(value))
        return "\(sign)\(symbol) \(absFormatted)"
    }
}

public final class TodayWidgetDataManager {
    public static let shared = TodayWidgetDataManager()
    public static let appGroupID = "group.farrell.bilo"
    public static let snapshotKey = "today_widget_snapshot"
    public static let fileName = "today_widget_snapshot.json"

    private var sharedFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
            .appendingPathComponent(Self.fileName)
    }

    private var suiteDefaults: UserDefaults? {
        UserDefaults(suiteName: Self.appGroupID)
    }

    private init() {}

    public func loadSnapshot() -> TodayWidgetSnapshot {
        // 1. Try reading from shared App Group directory file
        if let fileURL = sharedFileURL,
           let data = try? Data(contentsOf: fileURL),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot
        }

        // 2. Try reading from shared App Group UserDefaults suite
        if let data = suiteDefaults?.data(forKey: Self.snapshotKey),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot
        }

        // 3. Try reading from standard UserDefaults
        if let data = UserDefaults.standard.data(forKey: Self.snapshotKey),
           let snapshot = try? JSONDecoder().decode(TodayWidgetSnapshot.self, from: data) {
            return snapshot
        }

        // 4. Fallback to clean real zero-state (never fake placeholder numbers!)
        return TodayWidgetSnapshot(spentToday: 0, safePerDay: 0, currencyCode: "IDR", date: .now)
    }

    public func saveSnapshot(_ snapshot: TodayWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }

        // 1. Write to shared App Group directory file
        if let fileURL = sharedFileURL {
            try? data.write(to: fileURL, options: .atomic)
        }

        // 2. Write to shared App Group UserDefaults suite
        suiteDefaults?.set(data, forKey: Self.snapshotKey)

        // 3. Write to standard UserDefaults (in-app preview/fallback)
        UserDefaults.standard.set(data, forKey: Self.snapshotKey)

        // 4. Request WidgetKit to refresh timelines immediately
        WidgetCenter.shared.reloadTimelines(ofKind: "TodayExpenseWidget")
    }
}
