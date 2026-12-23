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
    guard let match = text.wholeMatch(of: patterns.clockTime),
      let hour = Int(match.1), let minute = Int(match.2 ?? "0"), minute < 60
    else { return nil }

    if let suffix = match.3 {
      guard (1...12).contains(hour) else { return nil }
      let meridiem = suffix.lowercased()
      let normalizedHour = (hour % 12) + (meridiem == "pm" ? 12 : 0)

      return ParsedTime(hour: normalizedHour, minute: minute, usesTwelveHourClock: true)
    }

    guard (0...23).contains(hour) else {
      return nil
    }

    return ParsedTime(hour: hour, minute: minute, usesTwelveHourClock: false)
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
    let pattern: Date.FormatString =
      usesTwelveHourClock
      ? "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits) \(dayPeriod: .standard(.abbreviated))"
      : "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
    let text = date.formatted(
      .verbatim(
        pattern,
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: timeZone,
        calendar: Calendar(identifier: .gregorian)
      )
    )
    return usesTwelveHourClock ? text.lowercased() : text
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
  }
}
