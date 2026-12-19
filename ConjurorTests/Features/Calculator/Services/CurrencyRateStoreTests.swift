import Foundation
import Testing

@testable import Conjuror

@Suite("Currency Rate Store")
@MainActor
struct CurrencyRateStoreTests {
  @Test("HTTP failures never supply exchange rates")
  func testHTTPError() async throws {
    let client = CurrencyRateClient(session: session(response: "unavailable"))
    let rates = try await client.fetch()
    #expect(rates == nil)
  }

  @Test("Out-of-range numbers cannot become currency rates")
  func testOverflow() async {
    let client = CurrencyRateClient(session: session(response: "overflow"))
    await #expect(throws: DecodingError.self) { try await client.fetch() }
  }

  @Test("Stale rates are replaced with valid quotes and disabling removes the cache")
  func testRefreshAndDisable() async throws {
    let defaults = makeTestUserDefaults()
    defaults.set(true, forKey: "settings.currencyConversionEnabled")
    let cache = CurrencyRateCache(
      url: FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
    )
    defer { try? cache.remove() }
    let stale = CurrencyRates(base: "USD", rates: ["GBP": 0.7], fetchedAt: .distantPast)
    try cache.save(stale)
    let store = CurrencyRateStore(
      userDefaults: defaults,
      cacheURL: cache.url,
      session: session(response: "rates")
    )
    #expect(store.rates == stale)
    store.start()
    await waitUntil { store.rates != stale }
    #expect(store.rates?.rates == ["EUR": 0.8])
    #expect(try cache.load() == store.rates)
    store.setEnabled(false)
    #expect(store.rates == nil)
    #expect(!FileManager.default.fileExists(atPath: cache.url.path))
    #expect(!CurrencyRateStore(userDefaults: defaults, cacheURL: cache.url).isEnabled)
  }

  private func session(response: String) -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [RatesProtocol.self]
    config.httpAdditionalHeaders = ["X-Fixture": response]
    return URLSession(configuration: config)
  }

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
      let store = CurrencyRateStore(
        userDefaults: userDefaults,
        cacheURL: cacheURL,
        session: session(response: "unexpected")
      )
      #expect(store.rates == rates)
      weakStore = store
      store.start()
      await Task.yield()
    }

    await waitUntil { weakStore == nil }
    #expect(weakStore == nil)
  }
}

private final class RatesProtocol: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    let fixture = request.value(forHTTPHeaderField: "X-Fixture")
    let body: String
    switch fixture {
    case "overflow":
      body = #"[{"base":"USD","quote":"EUR","rate":1e999}]"#
    case "rates", "unavailable":
      body = """
        [{"base":"USD","quote":"EUR","rate":0.8},
         {"base":"CAD","quote":"GBP","rate":1.2},
         {"base":"USD","quote":"JPY","rate":0},
         {"base":"USD","quote":"AUD","rate":-2}]
        """
    default:
      Issue.record("Unexpected exchange rate request")
      client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
      return
    }
    let response = HTTPURLResponse(
      url: request.url!,
      statusCode: fixture == "unavailable" ? 503 : 200,
      httpVersion: nil,
      headerFields: nil
    )!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
