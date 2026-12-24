import Foundation
import Testing

@testable import Conjuror

extension CalculatorEngineTests {
  @Test("Explicit time-zone abbreviations use fixed offsets")
  func testFixedOffsets() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(identifier: "Europe/London")!)

    let result = engine.evaluate("10:00 BST in EST")

    #expect(result?.sourceDisplay == "10:00")
    #expect(result?.display == "04:00")
    #expect(result?.targetBadge == "EST")
    #expect(result?.copyText == "04:00 EST")
    #expect(engine.evaluate(" 10:00 BST->EST ")?.copyText == "04:00 EST")
  }

  @Test("Standard and daylight abbreviations use distinct offsets")
  func testDaylightOffsets() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(secondsFromGMT: 0)!)

    #expect(engine.evaluate("10:00 EST in GMT")?.copyText == "15:00 GMT")
    #expect(engine.evaluate("10:00 EDT in GMT")?.copyText == "14:00 GMT")
    #expect(engine.evaluate("10:00 PST in GMT")?.copyText == "18:00 GMT")
    #expect(engine.evaluate("10:00 PDT in GMT")?.copyText == "17:00 GMT")
    #expect(engine.evaluate("10:00 CET in GMT")?.copyText == "09:00 GMT")
    #expect(engine.evaluate("10:00 CEST in GMT")?.copyText == "08:00 GMT")
    #expect(engine.evaluate("10:00 NZST in GMT")?.copyText == "22:00 GMT")
    #expect(engine.evaluate("10:00 NZDT in GMT")?.copyText == "21:00 GMT")
    #expect(engine.evaluate("10:00 NST in GMT")?.copyText == "13:30 GMT")
    #expect(engine.evaluate("10:00 NDT in GMT")?.copyText == "12:30 GMT")
  }

  @Test("Other macOS time-zone abbreviations are supported")
  func testSystemAbbreviations() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(secondsFromGMT: 0)!)

    #expect(engine.evaluate("10:00 EAT in IST")?.copyText == "12:30 IST")
    #expect(engine.evaluate("10:00 SGT in WAT")?.copyText == "03:00 WAT")
  }

  @Test("Bare time-zone input converts to the current time zone")
  func testDefaultTargetTimeZone() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(identifier: "Europe/London")!)

    let result = engine.evaluate("12:00 PST")

    #expect(result?.sourceDisplay == "12:00")
    #expect(result?.display == "21:00")
    #expect(result?.targetBadge == "BST")
    #expect(result?.copyText == "21:00 BST")
  }

  @Test("Current time zone is used when the source is omitted")
  func testDefaultSourceTimeZone() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(identifier: "Europe/London")!)

    let result = engine.evaluate("1:00 pm in PDT")

    #expect(result?.display == "5:00 am")
    #expect(result?.copyText == "5:00 am PDT")
  }

  @Test("Current context refreshes between evaluations")
  func testTimeZoneContextChanges() {
    var currentDate = ISO8601DateFormatter().date(from: "2026-08-12T12:00:00Z")!
    var currentTimeZone = TimeZone(identifier: "Europe/London")!
    let engine = CalculatorEngine(
      currentDate: { currentDate },
      currentTimeZone: { currentTimeZone }
    )

    #expect(engine.evaluate("10:00 in UTC")?.copyText == "09:00 UTC")

    currentDate = ISO8601DateFormatter().date(from: "2026-10-26T12:00:00Z")!
    #expect(engine.evaluate("10:00 in UTC")?.copyText == "10:00 UTC")

    currentTimeZone = TimeZone(identifier: "Asia/Tokyo")!
    #expect(engine.evaluate("10:00 in UTC")?.copyText == "01:00 UTC")
  }

  @Test("Time-zone connectors and day wrapping are supported")
  func testTimeZoneConnectors() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(secondsFromGMT: 0)!)

    #expect(engine.evaluate("23:30 UTC → JST")?.copyText == "08:30 JST")
    #expect(engine.evaluate("9am GMT -> PDT")?.copyText == "2:00 am PDT")
  }

  @Test("Clock formatting preserves midnight, noon and leading zeros")
  func testClockFormatting() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(secondsFromGMT: 0)!)

    let midnight = engine.evaluate("12:05 am UTC in NZST")
    #expect(midnight?.sourceDisplay == "12:05 am")
    #expect(midnight?.copyText == "12:05 pm NZST")
    #expect(engine.evaluate("12:05 pm NZST in UTC")?.copyText == "12:05 am UTC")
    #expect(engine.evaluate("00:05 UTC in JST")?.copyText == "09:05 JST")
    #expect(engine.evaluate("23:05 GMT in BST")?.copyText == "00:05 BST")
  }

  @Test("Clock suffixes accept mixed case and Unicode whitespace")
  func testClockSuffixes() {
    let engine = timeZoneEngine(currentTimeZone: TimeZone(secondsFromGMT: 0)!)
    #expect(engine.evaluate("9:05\tAm in UTC")?.copyText == "9:05 am UTC")
    #expect(engine.evaluate("9:05\u{202F}Pm in UTC")?.copyText == "9:05 pm UTC")
    #expect(engine.evaluate("9PM UTC->NST")?.copyText == "5:30 pm NST")
  }

  @Test("Clock output follows the resolved instant across a daylight saving gap")
  func testSkippedClockHour() {
    let engine = relativeDateEngine(
      currentDate: "2026-03-08T12:00:00Z",
      timeZone: TimeZone(identifier: "America/New_York")!
    )
    let result = engine.evaluate("2:30 in UTC")
    #expect(result?.sourceDisplay == "03:30")
    #expect(result?.copyText == "07:30 UTC")
  }

  @Test("Clock output wraps to the previous day before 1970")
  func testPreEpochClock() {
    let engine = relativeDateEngine(
      currentDate: "1960-01-01T12:00:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )
    #expect(engine.evaluate("00:05 UTC in NST")?.copyText == "20:35 NST")
  }

  @Test("Invalid time-zone input stays silent")
  func testInvalidTimeZoneInputStaysSilent() {
    for clock in ["25:00", "9:5", "9:", "9:02:03", "+2", "1:-1", "0am", "13pm", "pm"] {
      #expect(engine.evaluate("\(clock) GMT in EST") == nil)
    }
    #expect(engine.evaluate("10:60 GMT in EST") == nil)
    #expect(engine.evaluate("10:00 XYZ in EST") == nil)
    #expect(engine.evaluate("10:00 GMT in XYZ") == nil)
    #expect(engine.evaluate("10:00 in") == nil)
    #expect(engine.evaluate("10:00") == nil)
  }
}
