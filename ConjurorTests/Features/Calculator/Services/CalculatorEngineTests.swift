import Foundation
import Testing

@testable import Conjuror

@Suite("Calculator Engine")
struct CalculatorEngineTests {
  let engine = CalculatorEngine(
    locale: Locale(identifier: "en_US_POSIX")
  )

  @Test("Arithmetic precedence and parentheses are evaluated")
  func testArithmeticPrecedenceAndParentheses() {
    #expect(evaluate("2 + 3 * 4") == "14")
    #expect(evaluate("(2 + 3) * 4") == "20")
    #expect(evaluate("-2^2") == "-4")
    #expect(evaluate("2^3^2") == "512")
    #expect(evaluate("  (3.5 - 1)\t* 2  ") == "5")
    #expect(evaluate("8 ÷ 2 − 1") == "3")
    #expect(evaluate("1e-3 + 2") == "2.001")
  }

  @Test("Natural-language operators are recognized")
  func testNaturalLanguageOperators() {
    #expect(evaluate("2 plus 3 times 4") == "14")
    #expect(evaluate("20 divided by 4") == "5")
    #expect(evaluate("20 over 4") == "5")
    #expect(evaluate("10 mod 3") == "1")
    #expect(evaluate("2 to the power of 3") == "8")
    #expect(evaluate("2 MULTIPLIED BY 3") == "6")
    #expect(evaluate("2 Raised To 4") == "16")
  }

  @Test("Percentages use relative addition semantics")
  func testRelativePercentages() {
    #expect(evaluate("100 + 15%") == "115")
    #expect(evaluate("100 - 15%") == "85")
    #expect(evaluate("123 + 25% + 10%") == "169.125")
    #expect(evaluate("123 - 25% - 10%") == "83.025")
    #expect(evaluate("123 + (25% + 10%)") == "166.05")
    #expect(evaluate("20% of 50") == "10")
    #expect(evaluate("10% + 5%") == "0.15")
  }

  @Test("Constants, functions, and implicit multiplication are evaluated")
  func testConstantsAndFunctions() {
    #expect(evaluate("sqrt 9 + abs(-5)") == "8")
    #expect(evaluate("2pi") == "6.283185307")
    #expect(evaluate("4(2 + 3)") == "20")
  }

  @Test("Scientific notation signals calculator intent")
  func testScientificNotation() {
    let result = engine.evaluate("1e5")

    #expect(result?.display == "100,000")
    #expect(result?.copyText == "100000")
  }

  @Test("Ambiguous, invalid, and incomplete input stays silent")
  func testInvalidInput() {
    #expect(engine.evaluate("123") == nil)
    #expect(engine.evaluate("(123)") == nil)
    #expect(engine.evaluate("2 3") == nil)
    #expect(engine.evaluate("2 +") == nil)
    #expect(engine.evaluate("1 / 0") == nil)
    #expect(engine.evaluate("sqrt(-1)") == nil)
    #expect(engine.evaluate("1e400") == nil)
    #expect(engine.evaluate("notes") == nil)
  }

  @Test("Exact integers preserve localized digits and minus signs")
  func testLocalizedIntegerFormatting() {
    let arabic = CalculatorEngine(locale: Locale(identifier: "ar_EG"))
    let swedish = CalculatorEngine(locale: Locale(identifier: "sv_SE"))

    let result = arabic.evaluate("1234 + 1")
    #expect(result?.display == "١٬٢٣٥")
    #expect(result?.copyText == "١٢٣٥")
    #expect(swedish.evaluate("0 - 1234")?.copyText == "−1234")
    #expect(evaluate("0 / -1") == "0")
    #expect(evaluate("2^53") == "9007199254740992")
  }

  @Test("Grouped display and ungrouped copy text share fractional precision")
  func testLocalizedDecimalFormatting() {
    let german = CalculatorEngine(locale: Locale(identifier: "de_DE"))
    let result = german.evaluate("12345 kg to g")
    #expect(result?.sourceDisplay == "12.345")
    #expect(result?.display == "12.345.000")
    #expect(result?.copyText == "12345000 g")

    let fraction = german.evaluate("12345 + 0.25")
    #expect(fraction?.display == "12.345,25")
    #expect(fraction?.copyText == "12345,25")
  }

  @Test("Compact formatting uses ten significant digits")
  func testSignificantDigits() {
    let result = engine.evaluate("2 / 3")
    #expect(result?.display == "0.6666666667")
    #expect(result?.copyText == "0.6666666667")
  }

  @Test("Decimal rounding and scientific notation preserve precision at the boundaries")
  func testDecimalBoundaries() {
    #expect(evaluate("1e-5") == "1E-05")
    #expect(evaluate("1e-4") == "0.0001")
    #expect(evaluate("1.2345678905 + 0") == "1.23456789")
    #expect(evaluate("1.2345678915 + 0") == "1.234567892")
    #expect(evaluate("999999999.95 + 0") == "1000000000")
    #expect(evaluate("1000000000.25 + 0") == "1000000000")
  }

  @Test("Decimal grouping starts at four integer digits")
  func testDecimalGroupingThreshold() {
    let german = CalculatorEngine(locale: Locale(identifier: "de_DE"))
    #expect(german.evaluate("0 - 999.5")?.display == "-999,5")
    let result = german.evaluate("0 - 1000.5")
    #expect(result?.display == "-1.000,5")
    #expect(result?.copyText == "-1000,5")
  }

  func evaluate(_ expression: String) -> String? {
    engine.evaluate(expression)?.copyText
  }

  func relativeDateEngine(
    currentDate: String,
    timeZone: TimeZone
  ) -> CalculatorEngine {
    CalculatorEngine(
      locale: Locale(identifier: "en_US_POSIX"),
      currentDate: { ISO8601DateFormatter().date(from: currentDate)! },
      currentTimeZone: { timeZone }
    )
  }

  func timeZoneEngine(currentTimeZone: TimeZone) -> CalculatorEngine {
    CalculatorEngine(
      locale: Locale(identifier: "en_US_POSIX"),
      currentDate: { ISO8601DateFormatter().date(from: "2026-08-12T12:00:00Z")! },
      currentTimeZone: { currentTimeZone }
    )
  }
}
