import Foundation
import Testing

@testable import Conjuror

extension CalculatorEngineTests {
  @Test("Currency codes and symbols work when enabled")
  func testCurrencyCodesAndSymbols() {
    let rates = CurrencyRates(
      base: "USD",
      rates: ["EUR": 0.8, "GBP": 0.5, "JPY": 100],
      fetchedAt: Date()
    )

    #expect(engine.evaluate("100 USD to EUR", currencyRates: rates)?.copyText == "80.00 EUR")
    #expect(engine.evaluate("$50 in GBP", currencyRates: rates)?.copyText == "25.00 GBP")
    #expect(engine.evaluate("20 EUR → ¥", currencyRates: rates)?.copyText == "2500 JPY")
  }

  @Test("Arithmetic amounts convert, with the source currency attached or chained")
  func testArithmeticCurrencyAmounts() {
    let rates = CurrencyRates(
      base: "USD",
      rates: ["EUR": 0.8, "GBP": 0.5],
      fetchedAt: Date()
    )

    let chained = engine.evaluate("500*21 in gbp in usd", currencyRates: rates)
    #expect(chained?.copyText == "21000.00 USD")
    #expect(chained?.sourceDisplay == "10,500")
    #expect(chained?.targetBadge == "USD")
    let arrows = engine.evaluate(" 2+3->GBP→USD ", currencyRates: rates)
    #expect(arrows?.expression == "2+3->GBP→USD")
    #expect(arrows?.copyText == "10.00 USD")
    #expect(
      engine.evaluate("500*21 in GBP to EUR", currencyRates: rates)?.copyText == "16800.00 EUR"
    )
    #expect(engine.evaluate("500*21 GBP in USD", currencyRates: rates)?.copyText == "21000.00 USD")
    #expect(engine.evaluate("£(2 + 3) * 10 → $", currencyRates: rates)?.copyText == "100.00 USD")
    #expect(engine.evaluate("500*21 in gbp in parsecs", currencyRates: rates) == nil)
  }

  @Test("Bare currency converts to the locale currency")
  func testBareCurrencyConvertsToLocaleCurrency() {
    let localeEngine = CalculatorEngine(
      locale: Locale(identifier: "en_GB"),
      localeCurrencyCode: "GBP"
    )
    let rates = CurrencyRates(
      base: "USD",
      rates: ["CAD": 1.25, "GBP": 0.5],
      fetchedAt: Date()
    )

    let result = localeEngine.evaluate("1 CAD", currencyRates: rates)
    #expect(result?.copyText == "0.40 GBP")
    #expect(result?.targetBadge == "GBP")
    #expect(localeEngine.evaluate("1 GBP", currencyRates: rates) == nil)
  }

  @Test("Currency precision follows the target code when rates change")
  func testCurrencyPrecisionAcrossEvaluations() {
    let rates = CurrencyRates(
      base: "USD",
      rates: ["EUR": 1, "JPY": 100, "BHD": 0.375],
      fetchedAt: Date()
    )
    let result = engine.evaluate("1234 USD to EUR", currencyRates: rates)
    #expect(result?.display == "1,234.00")
    #expect(result?.copyText == "1234.00 EUR")
    #expect(engine.evaluate("1 USD to JPY", currencyRates: rates)?.copyText == "100 JPY")
    #expect(engine.evaluate("1 USD to BHD", currencyRates: rates)?.copyText == "0.375 BHD")

    let updated = CurrencyRates(base: "USD", rates: ["EUR": 0.5], fetchedAt: Date())
    #expect(engine.evaluate("1234 USD to EUR", currencyRates: updated)?.copyText == "617.00 EUR")
    #expect(engine.evaluate("1 USD to JPY", currencyRates: updated) == nil)
  }

  @Test("Localized currency rounds ties to even and keeps sub-cent precision")
  func testLocalizedCurrencyRounding() {
    let engine = CalculatorEngine(locale: Locale(identifier: "de_DE"))
    let rates = CurrencyRates(base: "USD", rates: ["EUR": 1], fetchedAt: Date())
    let result = engine.evaluate("-1234.125 USD->EUR", currencyRates: rates)
    #expect(result?.display == "-1.234,12")
    #expect(result?.copyText == "-1234,12 EUR")
    #expect(engine.evaluate("1.015 USD to EUR", currencyRates: rates)?.copyText == "1,02 EUR")
    #expect(engine.evaluate("0.005 USD to EUR", currencyRates: rates)?.copyText == "0,005 EUR")
  }

  @Test("Disabled or unavailable currency conversion stays silent")
  func testUnavailableCurrency() {
    #expect(engine.evaluate("100 USD to EUR", currencyRates: nil) == nil)
  }

  @Test(
    "Target fraction digits are respected and values below the minor unit widen"
  )
  func testCurrencyPrecision() {
    let rates = CurrencyRates(
      base: "USD",
      rates: ["BHD": 0.376, "EUR": 1, "IDR": 18_053, "JPY": 123.456],
      fetchedAt: Date()
    )

    #expect(
      engine.evaluate("123.456 USD to EUR", currencyRates: rates)?.copyText == "123.46 EUR"
    )
    #expect(
      engine.evaluate("1 IDR to USD", currencyRates: rates)?.copyText == "0.00005539 USD"
    )
    #expect(engine.evaluate("1 USD to JPY", currencyRates: rates)?.copyText == "123 JPY")
    #expect(engine.evaluate("1 USD to BHD", currencyRates: rates)?.copyText == "0.376 BHD")
  }
}
