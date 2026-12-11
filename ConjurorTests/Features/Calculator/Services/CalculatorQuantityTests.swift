import Testing

@testable import Conjuror

@Suite("Calculator Quantity")
struct CalculatorQuantityTests {
  private let engine = CalculatorEngine(
    formattingOptions: CalculatorFormattingOptions(localeIdentifier: "en_US_POSIX")
  )

  @Test("Explicit conversions work across supported dimensions")
  func testUnitConversions() {
    #expect(evaluate("10 km to miles") == "6.213711922 mi")
    #expect(evaluate("1 lb to kg") == "0.45359237 kg")
    #expect(evaluate("2 hours to minutes") == "120 min")
    #expect(evaluate("30 °C to °F") == "86 °F")
    #expect(evaluate("-40 c to f") == "-40 °F")
    #expect(evaluate("1 L to mL") == "1000 mL")
    #expect(evaluate("1 GiB to MiB") == "1024 MiB")
    #expect(evaluate("1e3 m to km") == "1 km")
    #expect(evaluate("1e-3 kg to g") == "1 g")
    #expect(evaluate("1e+3 g to kg") == "1 kg")
  }

  @Test("Average duration conversions accept singular, plural and fractional quantities")
  func testLongDurations() {
    #expect(evaluate("90 days in months") == "2.95687885 mo")
    #expect(evaluate("400 days to years") == "1.095140315 yr")
    #expect(evaluate("1000 days") == "142.8571429 wk")
    #expect(evaluate("14 days in weeks") == "2 wk")
    #expect(evaluate("2 years in days") == "730.5 day")
    #expect(evaluate("1 month in days") == "30.4375 day")
    #expect(evaluate("0.5 year to months") == "6 mo")
    #expect(evaluate("365.25 days to year") == "1 yr")
    #expect(evaluate("1 yr") == "365.25 day")
    #expect(evaluate("1 mo") == "30.4375 day")
    #expect(evaluate("0 days in years") == "0 yr")
    #expect(evaluate("1 year + 6 months to days") == "547.875 day")
    #expect(engine.evaluate("1 year to kg") == nil)
  }

  @Test("In and arrow separators are accepted")
  func testUnitConnectors() {
    #expect(evaluate("12 in in cm") == "30.48 cm")
    #expect(evaluate("1 gallon -> liters") == "3.785411784 L")
    #expect(evaluate("8 bits → bytes") == "1 B")
  }

  @Test("Locale grouping separators are not duplicated")
  func testUnitGrouping() {
    let localeEngine = CalculatorEngine(
      formattingOptions: CalculatorFormattingOptions(localeIdentifier: "en_US")
    )

    let result = localeEngine.evaluate("1 gb in mb")

    #expect(result?.display == "1,000")
    #expect(result?.copyText == "1000 MB")
  }

  @Test("Bare quantities use sensible default conversions")
  func testDefaultConversions() {
    let expectations = [
      ("1 kg", "2.204622622 lb", "lb"),
      ("1 g", "0.03527396195 oz", "oz"),
      ("1 mg", "0.001 g", "g"),
      ("100 lbs", "45.359237 kg", "kg"),
      ("1 oz", "28.34952312 g", "g"),
      ("1 m", "3.280839895 ft", "ft"),
      ("1 mm", "0.03937007874 in", "in"),
      ("1 yard", "0.9144 m", "m"),
      ("1 cm", "0.3937007874 in", "in"),
      ("1 inch", "2.54 cm", "cm"),
      ("1 km", "0.6213711922 mi", "mi"),
      ("1 mile", "1.609344 km", "km"),
      ("1 s", "0.01666666667 min", "min"),
      ("90 minutes", "1.5 hr", "hr"),
      ("1 hr", "60 min", "min"),
      ("1 day", "0.1428571429 wk", "wk"),
      ("1 wk", "7 day", "day"),
      ("30 c", "86 °F", "°F"),
      ("1 f", "-17.22222222 °C", "°C"),
      ("1 k", "-272.15 °C", "°C"),
      ("1 L", "0.2641720524 US gal", "US gal"),
      ("1 mL", "0.0338140227 US fl oz", "US fl oz"),
      ("1 tsp", "4.928921594 mL", "mL"),
      ("1 tbsp", "14.78676478 mL", "mL"),
      ("1 cup", "236.5882365 mL", "mL"),
      ("1 floz", "29.57352956 mL", "mL"),
      ("1 pint", "0.473176473 L", "L"),
      ("1 quart", "0.946352946 L", "L"),
      ("1 gallon", "3.785411784 L", "L"),
      ("1 byte", "8 bit", "bit"),
      ("1 bit", "0.125 B", "B"),
      ("1 kb", "0.9765625 KiB", "KiB"),
      ("1 mb", "0.9536743164 MiB", "MiB"),
      ("1 gb", "0.9313225746 GiB", "GiB"),
      ("1 tb", "0.9094947018 TiB", "TiB"),
      ("1 kib", "1.024 kB", "kB"),
      ("1 mib", "1.048576 MB", "MB"),
      ("1 GiB", "1.073741824 GB", "GB"),
      ("1 tib", "1.099511628 TB", "TB"),
    ]

    for (expression, copyText, targetBadge) in expectations {
      let result = engine.evaluate(expression)

      #expect(result?.copyText == copyText, Comment(rawValue: expression))
      #expect(result?.targetBadge == targetBadge, Comment(rawValue: expression))
    }
  }

  @Test("Typed arithmetic uses the last written unit")
  func testTypedArithmeticUsesLastWrittenUnit() {
    #expect(evaluate("10kg + 500g") == "10500 g")
    #expect(evaluate("2 hours - 30 minutes") == "90 min")
    #expect(evaluate("5 feet + 1m") == "2.524 m")
    #expect(evaluate("1hr + 30min to s") == "5400 s")
  }

  @Test("Composite quantities use the leading unit")
  func testCompositeQuantitiesUseLeadingUnit() {
    #expect(evaluate("5 ft 3 in") == "5.25 ft")
    #expect(evaluate("1hr30min") == "1.5 hr")
    #expect(evaluate("5ft 3in to cm") == "160.02 cm")
  }

  @Test("Temperature arithmetic requires matching scales")
  func testTemperatureArithmetic() {
    #expect(evaluate("10 c + 5 c") == "15 °C")
    #expect(engine.evaluate("10 c + 50 f") == nil)
  }

  @Test("Invalid and incompatible quantities stay silent")
  func testInvalidQuantities() {
    #expect(engine.evaluate("10 unknown") == nil)
    #expect(engine.evaluate("1 kg + 1 m") == nil)
    #expect(engine.evaluate("5 ft 3 kg") == nil)
    #expect(engine.evaluate("10 km to kg") == nil)
    #expect(engine.evaluate("1e kg to g") == nil)
    #expect(engine.evaluate("1e400 kg to g") == nil)
  }

  @Test("Results carry summarized source and target unit badge")
  func testConversionDisplay() {
    let result = engine.evaluate("1 cm in in")

    #expect(result?.sourceDisplay == "1")
    #expect(result?.display == "0.3937007874")
    #expect(result?.targetBadge == "in")
  }

  private func evaluate(_ expression: String) -> String? {
    engine.evaluate(expression)?.copyText
  }
}
