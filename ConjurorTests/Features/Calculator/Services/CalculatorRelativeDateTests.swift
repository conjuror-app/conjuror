import Foundation
import Testing

@testable import Conjuror

extension CalculatorEngineTests {
  @Test("Relative dates support calendar units in both directions")
  func testRelativeDates() {
    let engine = relativeDateEngine(
      currentDate: "2024-02-29T15:30:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("1 day from now")?.copyText == "Mar 1, 2024 at 3:30 PM")
    #expect(engine.evaluate("2 weeks ago")?.copyText == "Feb 15, 2024 at 3:30 PM")
    #expect(engine.evaluate("1 month from now")?.copyText == "Mar 29, 2024 at 3:30 PM")
    #expect(engine.evaluate("1 year ago")?.copyText == "Feb 28, 2023 at 3:30 PM")
    #expect(engine.evaluate(" 1 DAY FROM NOW ")?.copyText == "Mar 1, 2024 at 3:30 PM")
    #expect(engine.evaluate("2 weeks AGO")?.copyText == "Feb 15, 2024 at 3:30 PM")
  }

  @Test("Relative dates support fractional duration units")
  func testFractionalDates() {
    let engine = relativeDateEngine(
      currentDate: "2026-08-12T12:00:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("1.5 hours from now")?.copyText == "Aug 12, 2026 at 1:30 PM")
    #expect(engine.evaluate("90 minutes ago")?.copyText == "Aug 12, 2026 at 10:30 AM")
    #expect(engine.evaluate(".5 days from now")?.copyText == "Aug 13, 2026 at 12:00 AM")
    #expect(engine.evaluate("1.5 weeks ago")?.copyText == "Aug 2, 2026 at 12:00 AM")
  }

  @Test("Now plus or minus a duration matches the from-now and ago forms")
  func testNowArithmetic() {
    let engine = relativeDateEngine(
      currentDate: "2024-02-29T15:30:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("now + 1 day")?.copyText == "Mar 1, 2024 at 3:30 PM")
    #expect(engine.evaluate("NOW - 2 weeks")?.copyText == "Feb 15, 2024 at 3:30 PM")
    #expect(engine.evaluate("now+1.5hours")?.copyText == "Feb 29, 2024 at 5:00 PM")
    #expect(engine.evaluate("now + 1 year")?.copyText == "Feb 28, 2025 at 3:30 PM")
  }

  @Test("Second offsets show the seconds in the result")
  func testSecondOffsets() {
    let engine = relativeDateEngine(
      currentDate: "2026-08-12T12:00:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("now + 90 seconds")?.copyText == "Aug 12, 2026 at 12:01:30 PM")
    #expect(engine.evaluate("45 seconds ago")?.copyText == "Aug 12, 2026 at 11:59:15 AM")
  }

  @Test("Date differences default to days and accept a unit")
  func testDateDifferences() {
    let engine = relativeDateEngine(
      currentDate: "2026-10-15T10:28:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("now - 1 aug 2025 in days")?.copyText == "440.4361111 days")
    #expect(engine.evaluate("now - 1 aug 2025")?.copyText == "440.4361111 days")
    #expect(engine.evaluate("1 jan 2026 - 2025-01-01")?.copyText == "365 days")
    #expect(engine.evaluate("tomorrow - today")?.copyText == "1 day")
    #expect(engine.evaluate("now - 1 aug 2025 in months")?.copyText == "14 months")
    #expect(engine.evaluate("today - 1 january 1990 in years")?.copyText == "36 years")
    #expect(engine.evaluate("1 aug 2025 - 15 aug 2025 in weeks")?.copyText == "-2 weeks")
  }

  @Test("Typed dates accept duration offsets and stay dates without a time")
  func testTypedDateOffsets() {
    let engine = relativeDateEngine(
      currentDate: "2026-10-15T10:28:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("1 aug 2025 + 30 days")?.copyText == "Aug 31, 2025")
    #expect(engine.evaluate("2025-08-01 - 1 week")?.copyText == "Jul 25, 2025")
    #expect(engine.evaluate("aug 1 - 3 days")?.copyText == "Jul 29, 2026")
    #expect(engine.evaluate("tomorrow + 12 hours")?.copyText == "Oct 16, 2026 at 12:00 PM")
  }

  @Test("Date operands preserve ISO validation and English month spellings")
  func testDateOperandFormats() {
    let engine = relativeDateEngine(
      currentDate: "2024-01-01T12:00:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    #expect(engine.evaluate("2024-02-28 + 1 day")?.copyText == "Feb 29, 2024")
    #expect(engine.evaluate("2023-02-29 + 1 day") == nil)
    #expect(engine.evaluate("31 apr 2024 + 1 day") == nil)
    #expect(engine.evaluate("Feb 29, 1900 + 1 day") == nil)
    #expect(engine.evaluate("29 FEB 2000 + 1 day")?.copyText == "Mar 1, 2000")
    #expect(engine.evaluate("2024 Jan. 01 + 1 day")?.copyText == "Jan 2, 2024")
    #expect(engine.evaluate("1 SEPTEMBER 2024 + 1 day")?.copyText == "Sep 2, 2024")
    #expect(engine.evaluate("Mar 1, 2024 - 2024-02-29")?.copyText == "1 day")
  }

  @Test("Date spacing, case and hyphens follow the same rules for ASCII and Unicode spaces")
  func testDateSpelling() {
    let engine = relativeDateEngine(
      currentDate: "2026-10-15T10:28:00Z",
      timeZone: TimeZone(secondsFromGMT: 0)!
    )

    for space in [" ", "  ", "\u{a0}"] {
      let expected = [
        "2\(space)DAYS\(space)From\(space)Now": "Oct 17, 2026 at 10:28\u{202f}AM",
        "2025-08-01\(space)-\(space)1week": "Jul 25, 2025",
        "tomorrow-yesterday\(space)IN\(space)Hours": "48 hours",
        "today - 2026-10-01\(space)to\(space)week": "2 weeks",
      ]
      for (input, copyText) in expected {
        #expect(engine.evaluate(input)?.copyText == copyText, "\(input)")
      }
      #expect(engine.evaluate("2days\(space)ago") == nil)
      #expect(engine.evaluate("today\(space)+ 1. day") == nil)
      #expect(engine.evaluate("2026-10-15\(space)- 2026-10-01")?.copyText == "-36")
    }
  }

  @Test("Repeated midnight uses the later occurrence in Havana")
  func testRepeatedMidnight() {
    let engine = relativeDateEngine(
      currentDate: "1999-10-31T07:00:00Z",
      timeZone: TimeZone(identifier: "America/Havana")!
    )

    #expect(engine.evaluate("now - 31 oct 1999 in hours")?.copyText == "2 hours")
    #expect(engine.evaluate("now - 1999-10-31 in hours")?.copyText == "2 hours")
  }

  @Test("Hyphens in non-date expressions still reach the other evaluators")
  func testNonDateOperands() {
    #expect(evaluate("sqrt 9 + abs(-5)") == "8")
    #expect(evaluate("1e-3 kg to g") == "1 g")
    #expect(evaluate("1 gallon -> liters") == "3.785411784 L")
  }

  @Test("Cached date formats follow local year, time zone and time style changes")
  func testDateFormatterContextChanges() {
    let iso = ISO8601DateFormatter()
    var now = iso.date(from: "2024-12-31T23:30:00Z")!
    var zone = TimeZone(secondsFromGMT: 0)!
    let engine = CalculatorEngine(
      locale: Locale(identifier: "en_US_POSIX"),
      currentDate: { now },
      currentTimeZone: { zone }
    )

    #expect(engine.evaluate("Aug 1 + 1 day")?.copyText == "Aug 2, 2024")
    #expect(engine.evaluate("now + 1 hour")?.copyText == "Jan 1, 2025 at 12:30 AM")
    #expect(engine.evaluate("now + 1 second")?.copyText == "Dec 31, 2024 at 11:30:01 PM")

    now = iso.date(from: "2025-01-01T00:30:00Z")!
    #expect(engine.evaluate("Aug 1 + 1 day")?.copyText == "Aug 2, 2025")
    #expect(engine.evaluate("now + 1 hour")?.copyText == "Jan 1, 2025 at 1:30 AM")

    zone = TimeZone(identifier: "America/New_York")!
    #expect(engine.evaluate("Aug 1 + 1 day")?.copyText == "Aug 2, 2024")
    #expect(engine.evaluate("now + 1 hour")?.copyText == "Dec 31, 2024 at 8:30 PM")
    #expect(engine.evaluate("now + 1 second")?.copyText == "Dec 31, 2024 at 7:30:01 PM")
  }

  @Test("Whole days use calendar arithmetic across daylight saving time")
  func testDaylightSavingDates() {
    let engine = relativeDateEngine(
      currentDate: "2026-03-28T12:00:00Z",
      timeZone: TimeZone(identifier: "Europe/London")!
    )

    #expect(engine.evaluate("1 day from now")?.copyText == "Mar 29, 2026 at 12:00 PM")
  }

  @Test("Invalid relative dates stay silent")
  func testInvalidRelativeDatesStaySilent() {
    #expect(engine.evaluate("1.5 months from now") == nil)
    #expect(engine.evaluate("0 days from now") == nil)
    #expect(engine.evaluate("-5 days from now") == nil)
    #expect(engine.evaluate("5 days later") == nil)
    #expect(engine.evaluate("days from now") == nil)
    #expect(engine.evaluate("now") == nil)
    #expect(engine.evaluate("now + 1.5 months") == nil)
    #expect(engine.evaluate("now * 2 days") == nil)
    #expect(engine.evaluate("1 aug 2025 + 1.5 months") == nil)
    #expect(engine.evaluate("banana - 1 aug 2025") == nil)
    #expect(engine.evaluate("10 - 5")?.copyText == "5")
    #expect(engine.evaluate("9223372036854775807 days from now") == nil)
    #expect(engine.evaluate("9223372036854775808 days ago") == nil)
  }
}
