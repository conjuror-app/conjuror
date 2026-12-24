import Foundation

#if BLOOD_CALCULATOR
import CBloodCalculator
#endif

@MainActor
struct LauncherCalculator {
  private let fallback: CalculatorEngine
  #if BLOOD_CALCULATOR
  let blood: BloodBackend?
  #endif

  init(
    swift: CalculatorEngine? = nil,
    arguments: [String] = CommandLine.arguments,
    locale: Locale = .current
  ) {
    fallback =
      swift ?? CalculatorEngine(locale: locale, localeCurrencyCode: locale.currency?.identifier)
    #if BLOOD_CALCULATOR
    blood =
      swift == nil && arguments.contains("--blood-calculator") ? BloodBackend(locale: locale) : nil
    #endif
  }

  #if BLOOD_CALCULATOR
  // Swift accepts Unicode forms, repeated spaces and signed radix digits that Blood rejects.
  // Blood also stops at 128 levels of nesting, which shorter inputs cannot reach.
  private static func rejectionIsFinal(_ input: String) -> Bool {
    guard input.utf8.count <= 128 else { return false }
    var previous: UInt8 = 0
    for byte in input.utf8 {
      if byte >= 0x7F || byte < 0x20 { return false }
      if byte == UInt8(ascii: " ") && previous == byte { return false }
      if previous == UInt8(ascii: "0"),
        [UInt8(ascii: "x"), UInt8(ascii: "o"), UInt8(ascii: "b")].contains(byte | 0x20)
      {
        return false
      }
      previous = byte
    }
    return true
  }
  #endif

  func evaluate(_ input: String, currencyRates: CurrencyRates? = nil) -> CalculatorResult? {
    #if BLOOD_CALCULATOR
    // Keep digitless queries on Swift for constants and relative dates.
    let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
    if let blood, input.utf8.contains(where: digits.contains) {
      // Bare numbers and space-separated digits have no calculator intent.
      if input.utf8.allSatisfy({ digits.contains($0) || $0 == UInt8(ascii: " ") }) { return nil }
      if let result = blood.evaluate(input, currencyRates: currencyRates) { return result }
      // Swift dates accept more spellings. Its other evaluators would repeat the rejection.
      if blood.rejected, Self.rejectionIsFinal(input) { return fallback.evaluateDate(input) }
    }
    #endif
    return fallback.evaluate(input, currencyRates: currencyRates)
  }
}

#if BLOOD_CALCULATOR

// Blood's box handles are thread-local. Keep creation, calls and teardown on the main actor.
@MainActor
final class BloodBackend {
  // The main thread stays registered for the app lifetime.
  private static let registered = blood_thread_enter() == 0
  private let locale: Locale
  private let supported: Bool
  private let currency: String
  private let numbers: CalculatorNumberFormatter
  private var session: BloodCalculator?
  private var key: Key?
  private var second: Int64?
  private var disabled = false
  // True only when the last input reached Blood and it returned no result.
  private(set) var rejected = false

  init(locale: Locale = .current) {
    self.locale = locale
    supported =
      locale.language.languageCode == "en" && locale.decimalSeparator == "."
      && locale.groupingSeparator == "," && locale.numberingSystem.identifier == "latn"
    numbers = CalculatorNumberFormatter(locale: locale)
    currency = locale.currency?.identifier ?? ""
  }

  private struct Key: Equatable {
    let zone: String
    let offset: Int
    let hour: Int64
    let rates: CurrencyRates?
  }

  // nil always delegates to the Swift engine, including ordinary Blood rejections.
  func evaluate(
    _ input: String,
    currencyRates: CurrencyRates?,
    now: Date = Date(),
    zone: TimeZone = .current
  ) -> CalculatorResult? {
    rejected = false
    guard !disabled, !input.isEmpty, input.utf8.count <= 4096,
      supported, Self.registered,
      let timestamp = Int64(exactly: now.timeIntervalSince1970.rounded(.down))
    else { return nil }

    let current = Key(
      zone: zone.identifier,
      offset: zone.secondsFromGMT(for: now),
      hour: timestamp / 3600,
      rates: currencyRates
    )
    do {
      if current != key {
        let snapshot = Snapshot(
          now: now,
          zone: zone,
          key: current,
          currency: currency,
          numbers: numbers,
          includeDates: locale.identifier == "en_US_POSIX"
        )
        session = try BloodCalculator(snapshot: JSONEncoder().encode(snapshot))
        key = current
      } else if second != timestamp {
        try session?.updateClock(now)
      }
      second = timestamp
      guard let result = try session?.evaluate(input) else {
        rejected = session != nil
        return nil
      }

      // The port formats calendar results in POSIX English. Keep localized dates in Swift.
      if result.targetBadge == nil && Double(result.copyText) == nil
        && locale.identifier != "en_US_POSIX"
      {
        return nil
      }
      // A fixed offset cannot resolve a skipped or repeated local clock hour.
      if result.display.contains(":"),
        zone.secondsFromGMT(for: now.addingTimeInterval(-172_800))
          != zone.secondsFromGMT(for: now.addingTimeInterval(172_800))
      {
        return nil
      }
      return result
    } catch {
      session = nil
      disabled = true
      return nil
    }
  }

  private struct Snapshot: Encodable {
    struct Transition: Encodable {
      let at: Int
      let before: Int
      let after: Int
    }

    let now: String
    let offset: Int
    let badge: String
    let currency: String
    let base: String
    let rates: [String: Double]
    var zones = [String: Int]()
    var transitions = [Transition]()
    var precision = [String: Int]()

    init(
      now: Date,
      zone: TimeZone,
      key: Key,
      currency: String,
      numbers: CalculatorNumberFormatter,
      includeDates: Bool
    ) {
      self.now = ISO8601DateFormatter().string(from: now)
      offset = key.offset / 60
      badge = zone.abbreviation(for: now) ?? zone.identifier
      self.currency = currency
      base = key.rates?.base ?? ""
      rates = key.rates?.rates ?? [:]
      for name in TimeZone.abbreviationDictionary.keys {
        if let other = TimeZone(abbreviation: name) {
          zones[name] = other.secondsFromGMT(for: now) / 60
        }
      }
      if includeDates {
        var cursor = Date(timeIntervalSince1970: -2_208_988_800)
        while let change = zone.nextDaylightSavingTimeTransition(after: cursor),
          change.timeIntervalSince1970 < 7_258_118_400
        {
          transitions.append(
            Transition(
              at: Int(change.timeIntervalSince1970),
              before: zone.secondsFromGMT(for: change.addingTimeInterval(-1)) / 60,
              after: zone.secondsFromGMT(for: change) / 60
            )
          )
          cursor = change.addingTimeInterval(1)
        }
      }
      for code in [base] + rates.keys where !code.isEmpty {
        precision[code] = numbers.currencyFractionDigits(for: code)
      }
    }
  }
}
#endif
