import Foundation

final class RankedCatalog<Item: SearchIndexable> {
  private let history: RecencyStore
  private let queryHistory: QueryHistoryStore?
  private var index: SearchIndex<Item>
  private var recentUses: [String: Date]
  private var learnedQueries: [String: String]

  init(history: RecencyStore, queryHistory: QueryHistoryStore? = nil) {
    self.history = history
    self.queryHistory = queryHistory
    index = SearchIndex([])
    recentUses = history.load()
    learnedQueries = queryHistory?.load() ?? [:]
  }

  func replace(_ items: [Item], aliases: [String: String] = [:]) {
    index = SearchIndex(items, aliases: aliases)
  }

  func ranked(query: String) -> [Item] {
    let normalizedQuery = SearchText.normalized(query)
    let learnedKey = normalizedQuery.isEmpty ? nil : learnedQueries[normalizedQuery]

    return index.ranked(query: query, recency: recentUses, learnedKey: learnedKey)
  }

  func record(key: String, query: String = "") {
    recentUses = history.record(key: key)
    if let queryHistory {
      learnedQueries = queryHistory.record(query: query, key: key)
    }
  }

  func reloadHistory() {
    recentUses = history.load()
    learnedQueries = queryHistory?.load() ?? [:]
  }
}
