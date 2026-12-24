import Foundation

struct QueryHistoryStore {
  struct Entry: Codable, Equatable {
    let key: String
    let lastUsedAt: Double
  }

  static func applicationLaunches(userDefaults: UserDefaults = .standard) -> Self {
    Self(
      storageKey: "queryApplicationLaunches",
      limit: 200,
      userDefaults: userDefaults
    )
  }

  static func shortcutRuns(userDefaults: UserDefaults = .standard) -> Self {
    Self(
      storageKey: "queryShortcutRuns",
      limit: 100,
      userDefaults: userDefaults
    )
  }

  private let storageKey: UserDefaultsKey<Data>
  private let limit: Int
  private let userDefaults: UserDefaults

  init(storageKey: String, limit: Int, userDefaults: UserDefaults = .standard) {
    self.storageKey = UserDefaultsKey(storageKey)
    self.limit = limit
    self.userDefaults = userDefaults
  }

  func load() -> [String: String] {
    loadEntries().mapValues(\.key)
  }

  @discardableResult
  func record(query: String, key: String, at date: Date = Date()) -> [String: String] {
    let normalized = SearchText.normalized(query)

    guard !normalized.isEmpty, !key.isEmpty else {
      return load()
    }

    var entries = loadEntries()
    entries[normalized] = Entry(key: key, lastUsedAt: date.timeIntervalSince1970)
    let stored = limited(entries)

    if let data = try? JSONEncoder().encode(stored) {
      userDefaults.set(data, for: storageKey)
    }

    return stored.mapValues(\.key)
  }

  private func loadEntries() -> [String: Entry] {
    guard let data = userDefaults.value(for: storageKey),
      let decoded = try? JSONDecoder().decode([String: Entry].self, from: data)
    else {
      return [:]
    }

    return limited(decoded)
  }

  private func limited(_ entries: [String: Entry]) -> [String: Entry] {
    Dictionary(
      uniqueKeysWithValues:
        entries
        .sorted { $0.value.lastUsedAt > $1.value.lastUsedAt }
        .prefix(limit)
        .map { ($0.key, $0.value) }
    )
  }
}
