import Foundation

struct CalculatorEngine {
  private let formatters: CalculatorDateFormatters
  private let patterns = CalculatorPatterns()
  private let numbers: CalculatorNumberFormatter
  private let currentDate: () -> Date
  private let currentTimeZone: () -> TimeZone
  private let localeCurrencyCode: String?

  init(
    locale: Locale = .current,
    localeCurrencyCode: String? = Locale.current.currency?.identifier,
    currentDate: @escaping () -> Date = { Date() },
    currentTimeZone: @escaping () -> TimeZone = { .autoupdatingCurrent }
  ) {
    self.formatters = CalculatorDateFormatters(locale: locale)
    self.numbers = CalculatorNumberFormatter(locale: locale)
    self.currentDate = currentDate
    self.currentTimeZone = currentTimeZone
    self.localeCurrencyCode = localeCurrencyCode
  }

  func evaluate(
    _ expression: String,
    currencyRates: CurrencyRates? = nil
  ) -> CalculatorResult? {
    let trimmedExpression = CalculatorInput.trimmed(expression)

    guard !trimmedExpression.isEmpty else {
      return nil
    }

    let now = currentDate()
    let timeZone = currentTimeZone()
    if let result = date(trimmedExpression, now: now, timeZone: timeZone) {
      return result
    }

    // Dates can also consist entirely of digits, spaces and minus signs.
    if CalculatorInput.isNumericExpression(trimmedExpression) {
      return arithmetic(trimmedExpression)
    }

    let normalized = CalculatorInput.normalizeConversion(trimmedExpression)
    let parts = patterns.splitConversion(normalized)
    let zones = CalculatorTimeZoneEvaluator(
      patterns: patterns,
      currentDate: now,
      currentTimeZone: timeZone
    )
    if let result = zones.evaluate(trimmedExpression, parts: parts) {
      return result
    }

    let currency = CalculatorCurrencyEvaluator(
      patterns: patterns,
      numbers: numbers,
      localeCurrencyCode: localeCurrencyCode,
      rates: currencyRates
    )
    if let result = currency.evaluate(trimmedExpression, parts: parts) {
      return result
    }

    let canonical = normalized.lowercased()
    return CalculatorRadixEvaluator().evaluate(trimmedExpression, canonical: canonical)
      ?? CalculatorQuantityEvaluator(numbers: numbers).evaluate(
        trimmedExpression,
        canonical: canonical
      )
      ?? arithmetic(trimmedExpression)
  }

  func evaluateDate(_ expression: String) -> CalculatorResult? {
    // Skip evaluator setup unless the input could be a date.
    guard
      expression.utf8.contains(where: {
        switch $0 {
        case UInt8(ascii: "+"), UInt8(ascii: "-"), UInt8(ascii: "o"), UInt8(ascii: "O"),
          UInt8(ascii: "w"), UInt8(ascii: "W"):
          true
        default: false
        }
      })
    else { return nil }
    return date(
      CalculatorInput.trimmed(expression),
      now: currentDate(),
      timeZone: currentTimeZone()
    )
  }

  private func date(_ expression: String, now: Date, timeZone: TimeZone) -> CalculatorResult? {
    CalculatorRelativeDateEvaluator(
      formatters: formatters,
      patterns: patterns,
      currentDate: now,
      timeZone: timeZone,
      numbers: numbers
    ).evaluate(expression)
  }

  private func arithmetic(_ trimmedExpression: String) -> CalculatorResult? {
    guard let tokens = CalculatorLexer.tokenize(trimmedExpression) else {
      return nil
    }

    var parser = CalculatorParser(tokens: tokens)

    guard let value = parser.parse(),
      parser.hasCalculatorIntent,
      value.isFinite
    else {
      return nil
    }

    let result = numbers.number(value)

    return CalculatorResult(
      expression: trimmedExpression,
      display: result.display,
      copyText: result.copyText
    )
  }
}

enum CalculatorInput {
  static func trimmed(_ expression: String) -> String {
    expression.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func isNumericExpression(_ expression: String) -> Bool {
    expression.unicodeScalars.allSatisfy {
      switch $0 {
      case "0"..."9", ".", "+", "-", "*", "/", "^", "%", "(", ")", " ", "\t": true
      default: false
      }
    }
  }

  static func normalizeConversion(_ expression: String) -> String {
    guard expression.unicodeScalars.contains(">") || expression.unicodeScalars.contains("→") else {
      return expression
    }

    return
      expression
      .replacingOccurrences(of: "→", with: " to ")
      .replacingOccurrences(of: "->", with: " to ")
  }
}

typealias CalculatorConversionParts = (source: String, target: String?)

// Regex values are reused within an engine without sharing non-Sendable state globally.
final class CalculatorPatterns {
  let durationFromNow =
    /(?i)(\d+(?:\.\d+)?|\.\d+)\s+(second|minute|hour|day|week|month|year)s?\s+(from\s+now|ago)/
  let dateOffset =
    /(?i)(.+?)\s*([+-])\s*(\d+(?:\.\d+)?|\.\d+)\s*(second|minute|hour|day|week|month|year)s?/
  let dateDifference =
    /(?i)(.+?)\s*-\s*(.+?)(?:\s+(?:in|to)\s+(second|minute|hour|day|week|month|year)s?)?/
  let monthPrefix = /jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec/
  let isoDate = /\d{4}-\d{2}-\d{2}/
  let clockTime = /(\d{1,2})(?::(\d{2}))?\s*(am|pm)?/.ignoresCase()
  private let connector = #/ (?:to|in) /#.ignoresCase()

  func splitConversion(_ normalized: String) -> CalculatorConversionParts {
    guard
      let range = normalized.firstMatch(of: connector)?.range
    else {
      return (normalized, nil)
    }

    return (
      normalized[..<range.lowerBound].trimmingCharacters(in: .whitespaces),
      normalized[range.upperBound...].trimmingCharacters(in: .whitespaces)
    )
  }
}

final class CalculatorNumberFormatter {
  struct FormattedNumber {
    let display: String
    let copyText: String
  }

  private static let maximumExactInteger = 9_007_199_254_740_992.0
  private static let maximumSignificantDigits = 10

  private let locale: Locale
  private let fractionDigitsByCode = NSCache<NSString, NSNumber>()
  private let decimalSeparator: String
  private let groupingSeparator: String?

  init(locale: Locale) {
    self.locale = locale
    fractionDigitsByCode.countLimit = 256

    let formatter = NumberFormatter()
    formatter.locale = locale
    decimalSeparator = formatter.decimalSeparator ?? "."
    groupingSeparator = formatter.groupingSeparator
  }

  func number(_ value: Double) -> FormattedNumber {
    let normalizedValue = value == 0 ? 0 : value
    let magnitude = Swift.abs(normalizedValue)
    let text =
      if normalizedValue.rounded() == normalizedValue,
        magnitude <= Self.maximumExactInteger
      {
        Int64(normalizedValue).formatted(.number.grouping(.never).locale(locale))
      } else if magnitude >= 0.0001 && magnitude < 1e9 {
        normalizedValue.formatted(
          .number.precision(.significantDigits(1...Self.maximumSignificantDigits)).grouping(.never)
            .locale(locale)
        )
      } else {
        // Preserve the existing %g exponent and rounding conventions at the extremes.
        String(
          format: "%.*g",
          locale: locale,
          Self.maximumSignificantDigits,
          normalizedValue
        )
      }

    return formattedNumber(from: text)
  }

  func currency(_ value: Double, code: String) -> FormattedNumber? {
    guard value.isFinite else {
      return nil
    }

    let normalizedValue = value == 0 ? 0 : value
    let magnitude = Swift.abs(normalizedValue)
    let fractionDigits = currencyFractionDigits(for: code)
    let minorUnit = pow(10, -Double(fractionDigits))
    let text: String

    if magnitude < 1e-9 {
      text = String(format: "%.*f", locale: locale, fractionDigits, 0.0)
    } else if magnitude >= minorUnit {
      text = normalizedValue.formatted(
        .number.precision(.fractionLength(fractionDigits)).grouping(.never).locale(locale)
      )
    } else {
      let decimalPlaces = max(fractionDigits, 3 - Int(floor(log10(magnitude))))
      var formatted = String(
        format: "%.*f",
        locale: locale,
        decimalPlaces,
        normalizedValue
      )

      while formatted.hasSuffix("0") {
        formatted.removeLast()
      }

      text = formatted
    }

    return formattedNumber(from: text)
  }

  func currencyFractionDigits(for code: String) -> Int {
    let key = code as NSString
    if let cached = fractionDigitsByCode.object(forKey: key) {
      return cached.intValue
    }

    let formatter = NumberFormatter()
    formatter.locale = locale
    formatter.numberStyle = .currency
    formatter.currencyCode = code

    let count = formatter.maximumFractionDigits
    fractionDigitsByCode.setObject(NSNumber(value: count), forKey: key)
    return count
  }

  private func formattedNumber(from text: String) -> FormattedNumber {
    let copyText = groupingSeparator.map { text.replacingOccurrences(of: $0, with: "") } ?? text
    return FormattedNumber(display: grouped(copyText), copyText: copyText)
  }

  private func grouped(_ text: String) -> String {
    guard text.utf8.count > 3, !text.contains("e"), !text.contains("E") else {
      return text
    }

    let groupingSeparator = groupingSeparator ?? ","
    let sign = text.hasPrefix("-") ? "-" : ""
    let unsigned = sign.isEmpty ? text : String(text.dropFirst())
    if unsigned.prefix(4).contains(decimalSeparator) { return text }
    let parts = unsigned.components(separatedBy: decimalSeparator)
    let integer = parts[0]

    guard integer.count > 3 else {
      return text
    }

    var groupedInteger = ""

    for (index, digit) in integer.enumerated() {
      if index > 0, (integer.count - index).isMultiple(of: 3) {
        groupedInteger += groupingSeparator
      }

      groupedInteger.append(digit)
    }

    let fraction = parts.count > 1 ? decimalSeparator + parts[1] : ""

    return sign + groupedInteger + fraction
  }
}
