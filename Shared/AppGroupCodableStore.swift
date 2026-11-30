import Foundation

/// Adapter seam for keyed binary persistence shared across the app and widget extension.
public protocol KeyedDataStorage {
    func readCandidates(key: String, fileName: String) -> [Data]
    func write(_ data: Data, key: String, fileName: String)
    func remove(key: String, fileName: String)
}

/// Live 3-tier adapter: App Group JSON file -> App Group UserDefaults -> UserDefaults.standard.
public struct AppGroupDataStorage: KeyedDataStorage {
    public static let defaultAppGroupID = "group.farrell.bilo"

    public let appGroupID: String

    public init(appGroupID: String = Self.defaultAppGroupID) {
        self.appGroupID = appGroupID
    }

    private func sharedFileURL(fileName: String) -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(fileName)
    }

    private var suiteDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    public func readCandidates(key: String, fileName: String) -> [Data] {
        var candidates: [Data] = []
        if let fileURL = sharedFileURL(fileName: fileName), let fileData = try? Data(contentsOf: fileURL) {
            candidates.append(fileData)
        }
        if let suiteData = suiteDefaults?.data(forKey: key) {
            candidates.append(suiteData)
        }
        if let standardData = UserDefaults.standard.data(forKey: key) {
            candidates.append(standardData)
        }
        return candidates
    }

    public func write(_ data: Data, key: String, fileName: String) {
        if let fileURL = sharedFileURL(fileName: fileName) {
            try? data.write(to: fileURL, options: .atomic)
        }
        suiteDefaults?.set(data, forKey: key)
        UserDefaults.standard.set(data, forKey: key)
    }

    public func remove(key: String, fileName: String) {
        if let fileURL = sharedFileURL(fileName: fileName) {
            try? FileManager.default.removeItem(at: fileURL)
        }
        suiteDefaults?.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
    }
}

/// In-memory adapter for isolated, parallel-safe unit tests with zero disk or UserDefaults side effects.
public final class InMemoryKeyedDataStorage: KeyedDataStorage {
    private var store: [String: Data] = [:]

    public init() {}

    public func readCandidates(key: String, fileName: String) -> [Data] {
        guard let data = store[key] else { return [] }
        return [data]
    }

    public func write(_ data: Data, key: String, fileName: String) {
        store[key] = data
    }

    public func remove(key: String, fileName: String) {
        store.removeValue(forKey: key)
    }
}

/// Deep Codable persistence module backed by a `KeyedDataStorage` adapter seam.
public struct AppGroupCodableStore<Value: Codable> {
    public let key: String
    public let fileName: String
    public let storage: KeyedDataStorage

    public init(
        key: String,
        fileName: String,
        storage: KeyedDataStorage = AppGroupDataStorage()
    ) {
        self.key = key
        self.fileName = fileName
        self.storage = storage
    }

    public func load() -> Value? {
        let decoder = JSONDecoder()
        for data in storage.readCandidates(key: key, fileName: fileName) {
            if let decoded = try? decoder.decode(Value.self, from: data) {
                return decoded
            }
        }
        return nil
    }

    @discardableResult
    public func save(_ value: Value) -> Data? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        storage.write(data, key: key, fileName: fileName)
        return data
    }

    public func clear() {
        storage.remove(key: key, fileName: fileName)
    }
}
