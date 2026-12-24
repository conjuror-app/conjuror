import Foundation
import Testing

@testable import Conjuror

@Suite("Launcher calculator backend")
@MainActor
struct BloodBackendTests {
  private let enabled = ["Conjuror", "--blood-calculator"]
  private let english = Locale(identifier: "en_US_POSIX")

  @Test("The default engine and an explicitly injected engine stay on Swift")
  func normalBuild() {
    let plain = LauncherCalculator(arguments: [], locale: english)
    let injected = LauncherCalculator(
      swift: CalculatorEngine(locale: Locale(identifier: "de_DE")),
      arguments: enabled
    )
    #expect(plain.evaluate("1/2")?.copyText == "0.5")
    #expect(injected.evaluate("1/2")?.copyText == "0,5")
    #if BLOOD_CALCULATOR
    #expect(plain.blood == nil)
    #expect(injected.blood == nil)
    #endif
  }

  @Test("A request for Blood preserves localized Swift results")
  func localized() {
    let calculator = LauncherCalculator(arguments: enabled, locale: Locale(identifier: "de_DE"))
    #expect(calculator.evaluate("1/2")?.copyText == "0,5")
    #expect(calculator.evaluate("1/0") == nil)
  }

  #if BLOOD_CALCULATOR
  @Test("Searches and bare digits bypass native snapshot creation")
  func queryRouting() throws {
    let calculator = LauncherCalculator(arguments: enabled, locale: english)
    let blood = try #require(calculator.blood)
    // Touching Blood with these rates would disable it for the rest of the session.
    let invalid = CurrencyRates(base: "USD", rates: ["EUR": .nan], fetchedAt: Date())
    for input in ["safari", "123", " 123 ", "12 34"] {
      #expect(calculator.evaluate(input, currencyRates: invalid) == nil)
    }
    #expect(calculator.evaluate("pi", currencyRates: invalid)?.copyText == "3.141592654")
    #expect(calculator.evaluate("today - yesterday", currencyRates: invalid)?.copyText == "1 day")
    #expect(blood.evaluate("2+3", currencyRates: nil)?.copyText == "5")
    #expect(calculator.evaluate("1e2")?.copyText == "100")
    #expect(calculator.evaluate("1 in") != nil)
  }

  @Test("Default target badges refresh when the local zone changes at the same offset")
  func badgeRefresh() throws {
    let blood = BloodBackend(locale: english)
    let now = try #require(ISO8601DateFormatter().date(from: "2026-08-12T12:00:00Z"))
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let lagos = try #require(TimeZone(identifier: "Africa/Lagos"))
    for zone in [london, lagos] {
      let result = blood.evaluate("12:00 PST", currencyRates: nil, now: now, zone: zone)
      #expect(result?.targetBadge == zone.abbreviation(for: now))
    }
  }

  @Test("The launch flag enables native evaluation and Swift handles rejected input")
  func native() throws {
    let calculator = LauncherCalculator(arguments: enabled, locale: english)
    let blood = try #require(calculator.blood)
    #expect(blood.evaluate("2 + 3", currencyRates: nil)?.copyText == "5")
    #expect(blood.evaluate("5ft 3in to cm", currencyRates: nil)?.copyText == "160.02 cm")
    #expect(blood.evaluate("255 to hex", currencyRates: nil)?.copyText == "0xFF")
    let clock = "9:05\u{202f}Pm UTC in GMT"
    #expect(blood.evaluate(clock, currencyRates: nil) == nil)
    #expect(calculator.evaluate(clock)?.copyText == "9:05 pm GMT")
    #expect(calculator.evaluate("1/0") == nil)
    #expect(blood.evaluate("1+2", currencyRates: nil)?.copyText == "3")
  }

  @Test("Inputs that only Blood rejects keep their Swift results")
  func rejections() throws {
    let calculator = LauncherCalculator(arguments: enabled, locale: english)
    let blood = try #require(calculator.blood)
    let swift = CalculatorEngine(locale: english)
    let nested = String(repeating: "(", count: 150) + "1+1" + String(repeating: ")", count: 150)
    for input in ["1 aug 2025 - 15 aug 202", "10:00  UTC in GMT", "0x-0", "2\u{a0}+ 3", nested] {
      let expected = try #require(swift.evaluate(input))
      #expect(blood.evaluate(input, currencyRates: nil) == nil)
      #expect(calculator.evaluate(input) == expected)
    }
    for input in ["2 +", "1 / 0", "1 kg + 1 m", "10:00 XYZ in GMT"] {
      #expect(calculator.evaluate(input) == nil)
    }
  }

  @Test("Native currency rounding matches Swift on decimal ties")
  func currencyRounding() {
    let blood = BloodBackend(locale: english)
    let swift = CalculatorEngine(locale: english)
    let rates = CurrencyRates(base: "USD", rates: ["GBP": 0.5, "JPY": 100], fetchedAt: Date())
    for (input, copyText) in [
      ("123.45 USD to GBP", "61.72 GBP"), ("5 JPY to GBP", "0.02 GBP"),
      ("-0.003125 USD to GBP", "-0.001562 GBP"), ("0.025 USD to JPY", "2 JPY"),
    ] {
      #expect(blood.evaluate(input, currencyRates: rates)?.copyText == copyText)
      #expect(swift.evaluate(input, currencyRates: rates)?.copyText == copyText)
    }
  }

  @Test("Native snapshots track rate changes, removal, clock ticks and zone changes")
  func refresh() throws {
    let blood = BloodBackend(locale: english)
    let now = try #require(ISO8601DateFormatter().date(from: "2026-08-12T12:00:00Z"))
    let utc = try #require(TimeZone(secondsFromGMT: 0))
    let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
    for rate in [0.8, 0.9] {
      let rates = CurrencyRates(base: "USD", rates: ["EUR": rate], fetchedAt: now)
      let result = blood.evaluate("100 USD to EUR", currencyRates: rates, now: now, zone: utc)
      #expect(result?.copyText == (rate == 0.8 ? "80.00 EUR" : "90.00 EUR"))
    }
    #expect(blood.evaluate("100 USD to EUR", currencyRates: nil, now: now, zone: utc) == nil)
    #expect(
      blood.evaluate(
        "1 hour from now",
        currencyRates: nil,
        now: now.addingTimeInterval(60),
        zone: utc
      )?.copyText == "Aug 12, 2026 at 1:01 PM"
    )
    #expect(
      blood.evaluate("10:00 in UTC", currencyRates: nil, now: now, zone: tokyo)?.copyText
        == "01:00 UTC"
    )
  }

  @Test("Localized calendar results and clocks near transitions defer to Swift")
  func calendarFallback() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let now = try #require(ISO8601DateFormatter().date(from: "2026-03-29T12:00:00Z"))
    let blood = BloodBackend(locale: Locale(identifier: "en_GB"))
    #expect(blood.evaluate("1+1", currencyRates: nil, now: now, zone: london)?.copyText == "2")
    #expect(blood.evaluate("1 day from now", currencyRates: nil, now: now, zone: london) == nil)
    #expect(blood.evaluate("1:30 in UTC", currencyRates: nil, now: now, zone: london) == nil)
    #expect(
      blood.evaluate(
        "1:30 in UTC",
        currencyRates: nil,
        now: now.addingTimeInterval(604800),
        zone: london
      )?.copyText == "00:30 UTC"
    )
  }

  @Test("A failed snapshot disables the native session and keeps Swift available")
  func failure() throws {
    let calculator = LauncherCalculator(arguments: enabled, locale: english)
    let blood = try #require(calculator.blood)
    let invalid = CurrencyRates(base: "USD", rates: ["EUR": .nan], fetchedAt: Date())
    #expect(calculator.evaluate("1+2", currencyRates: invalid)?.copyText == "3")
    #expect(blood.evaluate("1+2", currencyRates: nil) == nil)
    #expect(calculator.evaluate("2+2")?.copyText == "4")
  }
  #endif
}
