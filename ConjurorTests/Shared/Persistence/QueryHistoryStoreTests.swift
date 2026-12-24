import Foundation
import Testing

@testable import Conjuror

@Suite("Query history store")
struct QueryHistoryStoreTests {
  @Test("Remembers the chosen item per normalized query and persists across loads")
  func testPersistsQueryMappings() {
    let defaults = makeTestUserDefaults()
    let store = QueryHistoryStore(storageKey: "testQueryHistory", limit: 10, userDefaults: defaults)

    store.record(query: "  S ", key: "/Applications/Slack.app")
    store.record(query: "sa", key: "/Applications/Safari.app")

    let reloaded = QueryHistoryStore(
      storageKey: "testQueryHistory",
      limit: 10,
      userDefaults: defaults
    )
    #expect(reloaded.load()["s"] == "/Applications/Slack.app")
    #expect(reloaded.load()["sa"] == "/Applications/Safari.app")
  }

  @Test("Enforces LRU limit when exceeding capacity")
  func testEvictsOldestQueries() {
    let defaults = makeTestUserDefaults()
    let store = QueryHistoryStore(storageKey: "testQueryLimit", limit: 2, userDefaults: defaults)

    store.record(query: "a", key: "app.a", at: Date(timeIntervalSince1970: 10))
    store.record(query: "b", key: "app.b", at: Date(timeIntervalSince1970: 20))
    store.record(query: "c", key: "app.c", at: Date(timeIntervalSince1970: 30))

    let loaded = store.load()
    #expect(loaded.count == 2)
    #expect(loaded["a"] == nil)
    #expect(loaded["b"] == "app.b")
    #expect(loaded["c"] == "app.c")
  }
}
