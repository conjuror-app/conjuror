import Foundation
import Testing

@testable import Conjuror

@Suite("Currency Rate Store")
@MainActor
struct CurrencyRateStoreTests {
  @Test("Refresh task does not retain the store while sleeping")
  func testRefreshReleasesStore() async throws {
    let userDefaults = makeTestUserDefaults()
    userDefaults.set(true, forKey: "settings.currencyConversionEnabled")
    let cacheURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("CurrencyRateStoreTests-\(UUID().uuidString).json")
    let rates = CurrencyRates(
      base: "USD",
      rates: ["GBP": 0.75],
      fetchedAt: Date()
    )
    try JSONEncoder().encode(rates).write(to: cacheURL)
    defer { try? FileManager.default.removeItem(at: cacheURL) }

    weak var weakStore: CurrencyRateStore?

    do {
      let store = CurrencyRateStore(userDefaults: userDefaults, cacheURL: cacheURL)
      weakStore = store
      store.start()
      await Task.yield()
    }

    await waitUntil { weakStore == nil }
    #expect(weakStore == nil)
  }
}
