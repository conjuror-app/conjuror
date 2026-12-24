import Foundation

struct CalculatorTimeZoneEvaluator {
  private static let fixedOffsets = [
    "UTC": 0,
    "GMT": 0,
    "WET": 0,
    "WEST": 3_600,
    "BST": 3_600,
    "CET": 3_600,
    "CEST": 7_200,
    "EET": 7_200,
    "EEST": 10_800,
    "MSK": 10_800,
    "MSD": 14_400,
    "IRST": 12_600,
    "JST": 32_400,
    "NZST": 43_200,
    "NZDT": 46_800,
    "EST": -18_000,
    "EDT": -14_400,
    "CST": -21_600,
    "CDT": -18_000,
    "MST": -25_200,
    "MDT": -21_600,
    "PST": -28_800,
    "PDT": -25_200,
    "AKST": -32_400,
    "AKDT": -28_800,
    "AST": -14_400,
    "ADT": -10_800,
    "NST": -12_600,
    "NDT": -9_000,
    "CLT": -14_400,
    "CLST": -10_800,
    "BRT": -10_800,
    "BRST": -7_200,
  ]

  let patterns: CalculatorPatterns
  let currentDate: Date
  let currentTimeZone: TimeZone

  func evaluate(_ expression: String, parts: CalculatorConversionParts) -> CalculatorResult? {
    guard let conversion = parse(parts),
      let date = date(for: conversion.time, in: conversion.sourceTimeZone)
    else {
      return nil
    }

    let targetBadge =
      conversion.targetAbbreviation
      ?? conversion.targetTimeZone.abbreviation(for: date)
      ?? conversion.targetTimeZone.identifier
    let sourceDisplay = format(
      date,
      in: conversion.sourceTimeZone,
      usesTwelveHourClock: conversion.time.usesTwelveHourClock
    )
    let display = format(
      date,
      in: conversion.targetTimeZone,
      usesTwelveHourClock: conversion.time.usesTwelveHourClock
    )

    return CalculatorResult(
      expression: expression,
      display: display,
      copyText: display + " " + targetBadge,
      sourceDisplay: sourceDisplay,
      targetBadge: targetBadge
    )
  }

  private func parse(_ parts: CalculatorConversionParts) -> Conversion? {
    let (left, targetName) = parts

    let targetTimeZone: TimeZone
    let targetAbbreviation: String?

    if let targetName {
      guard let explicitTargetTimeZone = timeZone(abbreviated: targetName) else {
        return nil
      }

      targetTimeZone = explicitTargetTimeZone
      targetAbbreviation = targetName.uppercased()
    } else {
      targetTimeZone = currentTimeZone
      targetAbbreviation = nil
    }

    let words = left.split(whereSeparator: \.isWhitespace)

    guard !words.isEmpty else {
      return nil
    }

    var sourceTimeZone = currentTimeZone
    var timeText = left

    if let sourceName = words.last.map(String.init),
      let explicitSourceTimeZone = timeZone(abbreviated: sourceName)
    {
      sourceTimeZone = explicitSourceTimeZone
      timeText = words.dropLast().joined(separator: " ")
    } else if targetName == nil {
      return nil
    }

    guard let time = parseTime(timeText) else {
      return nil
    }

    return Conversion(
      time: time,
      sourceTimeZone: sourceTimeZone,
      targetTimeZone: targetTimeZone,
      targetAbbreviation: targetAbbreviation
    )
  }

  private func parseTime(_ text: String) -> ParsedTime? {
    guard text.utf8.allSatisfy({ $0 < 128 }) else {
      guard let match = text.wholeMatch(of: patterns.clockTime) else { return nil }
      return ParsedTime(hour: match.1, minute: match.2, suffix: match.3)
    }

    var clock = text[...]
    let suffix = clock.suffix(2).lowercased()
    let hasPeriod = suffix == "am" || suffix == "pm"
    if hasPeriod { clock = clock.dropLast(2) }
    while clock.last?.isWhitespace == true { clock = clock.dropLast() }

    let fields = clock.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
    let minute = fields.count == 2 ? fields[1] : nil
    guard (1...2).contains(fields[0].count), fields[0].allSatisfy(\.isNumber) else { return nil }
    if let minute {
      guard minute.count == 2, minute.allSatisfy(\.isNumber) else { return nil }
    }

    return ParsedTime(hour: fields[0], minute: minute, suffix: hasPeriod ? suffix[...] : nil)
  }

  private func timeZone(abbreviated text: String) -> TimeZone? {
    let abbreviation = text.uppercased()

    if let offset = Self.fixedOffsets[abbreviation] {
      return TimeZone(secondsFromGMT: offset)
    }

    guard TimeZone.abbreviationDictionary[abbreviation] != nil,
      let timeZone = TimeZone(abbreviation: abbreviation)
    else {
      return nil
    }

    return TimeZone(secondsFromGMT: timeZone.secondsFromGMT(for: currentDate))
  }

  private func date(for time: ParsedTime, in timeZone: TimeZone) -> Date? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let day = calendar.dateComponents([.year, .month, .day], from: currentDate)
    var components = DateComponents()
    components.calendar = calendar
    components.timeZone = timeZone
    components.year = day.year
    components.month = day.month
    components.day = day.day
    components.hour = time.hour
    components.minute = time.minute

    return calendar.date(from: components)
  }

  private func format(
    _ date: Date,
    in timeZone: TimeZone,
    usesTwelveHourClock: Bool
  ) -> String {
    let seconds = Int(floor(date.timeIntervalSince1970)) + timeZone.secondsFromGMT(for: date)
    // Normalize negative remainders for dates before the Unix epoch.
    let secondsOfDay = seconds % 86_400
    let minutes = (secondsOfDay < 0 ? secondsOfDay + 86_400 : secondsOfDay) / 60
    let hour = minutes / 60
    let minute = minutes % 60
    let minuteText = minute < 10 ? "0" + String(minute) : String(minute)
    if usesTwelveHourClock {
      let displayHour = hour % 12 == 0 ? 12 : hour % 12
      return "\(displayHour):\(minuteText) " + (hour < 12 ? "am" : "pm")
    }
    return (hour < 10 ? "0" : "") + String(hour) + ":" + minuteText
  }
}

private extension CalculatorTimeZoneEvaluator {
  struct Conversion {
    let time: ParsedTime
    let sourceTimeZone: TimeZone
    let targetTimeZone: TimeZone
    let targetAbbreviation: String?
  }

  struct ParsedTime {
    let hour: Int
    let minute: Int
    let usesTwelveHourClock: Bool

    init?(hour: Substring, minute: Substring?, suffix: Substring?) {
      guard let hour = Int(hour), let minute = Int(minute ?? "0"), minute < 60 else { return nil }
      if let suffix {
        guard (1...12).contains(hour) else { return nil }
        self.hour = hour % 12 + (suffix.lowercased() == "pm" ? 12 : 0)
      } else {
        guard (0...23).contains(hour) else { return nil }
        self.hour = hour
      }
      self.minute = minute
      usesTwelveHourClock = suffix != nil
    }
  }
}
