import Foundation

struct CalculatorRelativeDateEvaluator {
  private enum Unit: String {
    case day
    case hour
    case minute
    case month
    case second
    case week
    case year

    var calendarComponent: Calendar.Component {
      switch self {
      case .day: .day
      case .hour: .hour
      case .minute: .minute
      case .month: .month
      case .second: .second
      case .week: .weekOfYear
      case .year: .year
      }
    }

    var secondsPerUnit: Double? {
      switch self {
      case .second: 1
      case .minute: 60
      case .hour: 3_600
      case .day: 86_400
      case .week: 604_800
      case .month, .year: nil
      }
    }
  }

  private struct Operand {
    let date: Date
    let includesTime: Bool
  }

  private static let monthNumbers = [
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9,
    "oct": 10, "nov": 11, "dec": 12,
  ]

  private static let isoDateFormat = "yyyy-MM-dd"
  // Foundation also accepts some named months with yyyy-MM-dd, such as "2024 Jan. 01".
  private static let dateFormats = [
    "d MMM yyyy", "d MMMM yyyy", "MMM d yyyy", "MMMM d yyyy", "MMM d, yyyy", "MMMM d, yyyy",
    isoDateFormat, "d MMM", "d MMMM", "MMM d", "MMMM d",
  ]

  private let formatters: CalculatorDateFormatters
  private let patterns: CalculatorPatterns
  private let currentDate: Date
  private let timeZone: TimeZone
  private let numbers: CalculatorNumberFormatter
  private let calendar: Calendar

  init(
    formatters: CalculatorDateFormatters,
    patterns: CalculatorPatterns,
    currentDate: Date,
    timeZone: TimeZone,
    numbers: CalculatorNumberFormatter
  ) {
    self.formatters = formatters
    self.patterns = patterns
    self.currentDate = currentDate
    self.timeZone = timeZone
    self.numbers = numbers

    var calendar = Calendar.autoupdatingCurrent
    calendar.timeZone = timeZone
    self.calendar = calendar
  }

  func evaluate(_ expression: String) -> CalculatorResult? {
    // The only unsigned forms end in “from now” or “ago”.
    switch expression.last {
    case "w", "W", "o", "O":
      if let result = durationFromNow(expression) { return result }
    default: break
    }

    // The hyphen in a conversion arrow is not a subtraction operator.
    let bytes = expression.utf8
    let hasMinus = bytes.indices.contains { i in
      bytes[i] == UInt8(ascii: "-") && bytes[bytes.index(after: i)...].first != UInt8(ascii: ">")
    }
    guard hasMinus || bytes.contains(UInt8(ascii: "+")) else { return nil }

    if let result = offsetDate(expression) { return result }
    return hasMinus ? difference(expression) : nil
  }

  private func durationFromNow(_ expression: String) -> CalculatorResult? {
    guard
      let match = expression.wholeMatch(of: patterns.durationFromNow)
    else {
      return nil
    }

    return offsetResult(
      expression: expression,
      operand: Operand(date: currentDate, includesTime: true),
      isSubtracting: match.3.lowercased() == "ago",
      amountText: match.1,
      unitText: match.2
    )
  }

  private func offsetDate(_ expression: String) -> CalculatorResult? {
    guard
      let match = expression.wholeMatch(of: patterns.dateOffset),
      let operand = operand(from: match.1)
    else {
      return nil
    }

    return offsetResult(
      expression: expression,
      operand: operand,
      isSubtracting: match.2 == "-",
      amountText: match.3,
      unitText: match.4
    )
  }

  private func difference(_ expression: String) -> CalculatorResult? {
    guard
      let match = expression.wholeMatch(of: patterns.dateDifference),
      let end = operand(from: match.1),
      let start = operand(from: match.2)
    else {
      return nil
    }

    let unit = match.3.flatMap { Unit(rawValue: $0.lowercased()) } ?? .day

    guard let value = difference(from: start, to: end, in: unit) else {
      return nil
    }

    let unitName = abs(value) == 1 ? unit.rawValue : unit.rawValue + "s"

    let result = numbers.number(value)

    return CalculatorResult(
      expression: expression,
      display: "\(result.display) \(unitName)",
      copyText: "\(result.copyText) \(unitName)"
    )
  }

  private func offsetResult(
    expression: String,
    operand: Operand,
    isSubtracting: Bool,
    amountText: Substring,
    unitText: Substring
  ) -> CalculatorResult? {
    guard let amount = Double(amountText),
      amount > 0,
      amount < Double(Int.max),
      amount.isFinite,
      let unit = Unit(rawValue: unitText.lowercased()),
      let date = date(byAdding: isSubtracting ? -amount : amount, unit: unit, to: operand.date)
    else {
      return nil
    }

    let style: DateFormatter.Style =
      switch unit {
      case .second: .medium
      case .minute, .hour: .short
      case .day, .week, .month, .year:
        operand.includesTime || date != calendar.startOfDay(for: date) ? .short : .none
      }

    let formattedDate = formatters.string(from: date, timeStyle: style, timeZone: timeZone)

    return CalculatorResult(
      expression: expression,
      display: formattedDate,
      copyText: formattedDate
    )
  }

  // Only handle unambiguous, fully specified dates here. Other spellings and
  // dates without a year still use the existing DateFormatter rules.
  private static func explicitComponents(_ text: String) -> DateComponents? {
    if text.utf8.count == 10, text.utf8.contains(UInt8(ascii: "-")) {
      let parts = text.split(separator: "-", omittingEmptySubsequences: false)
      guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
        !text.contains("+"),
        let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
      else { return nil }
      return DateComponents(year: year, month: month, day: day, hour: 0)
    }

    let parts = text.split(separator: " ", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[2].count == 4, let year = Int(parts[2]) else { return nil }

    let dayText: Substring
    let monthText: Substring
    if parts[1].last == "," {
      monthText = parts[0]
      dayText = parts[1].dropLast()
    } else {
      dayText = parts[0]
      monthText = parts[1]
    }
    guard (1...2).contains(dayText.count), dayText.first != "+",
      let day = Int(dayText), let month = monthNumbers[String(monthText)]
    else { return nil }
    return DateComponents(year: year, month: month, day: day, hour: 0)
  }

  private func explicitDate(_ text: String) -> Date? {
    guard let fields = Self.explicitComponents(text), let year = fields.year, year >= 1900
    else { return nil }

    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    // Calendar normalizes invalid dates such as February 30. Require a round trip.
    guard let date = gregorian.date(from: fields),
      gregorian.dateComponents([.year, .month, .day, .hour], from: date) == fields
    else { return nil }

    // Calendar and DateFormatter can choose different occurrences of a repeated midnight.
    let before = timeZone.secondsFromGMT(for: date.addingTimeInterval(-86_400))
    let after = timeZone.secondsFromGMT(for: date.addingTimeInterval(86_400))
    return before == after ? date : nil
  }

  private func operand(from text: Substring) -> Operand? {
    let text = text.trimmingCharacters(in: .whitespaces).lowercased()
    let today = calendar.startOfDay(for: currentDate)

    switch text {
    case "now":
      return Operand(date: currentDate, includesTime: true)
    case "today":
      return Operand(date: today, includesTime: false)
    case "tomorrow", "yesterday":
      return calendar.date(byAdding: .day, value: text == "tomorrow" ? 1 : -1, to: today)
        .map { Operand(date: $0, includesTime: false) }
    default:
      if let date = explicitDate(text) { return Operand(date: date, includesTime: false) }
      let isISODate = text.wholeMatch(of: patterns.isoDate) != nil
      guard isISODate || text.contains(patterns.monthPrefix) else {
        return nil
      }

      let formats = isISODate ? [Self.isoDateFormat] : Self.dateFormats
      for format in formats {
        if let date = formatters.date(from: text, format: format, timeZone: timeZone, today: today)
        {
          return Operand(date: date, includesTime: false)
        }
      }
      return nil
    }
  }

  private func date(byAdding amount: Double, unit: Unit, to start: Date) -> Date? {
    let wholeAmount = Int(amount.rounded(.towardZero))
    let fraction = amount - Double(wholeAmount)

    guard unit.secondsPerUnit != nil || fraction == 0,
      let wholeDate = calendar.date(byAdding: unit.calendarComponent, value: wholeAmount, to: start)
    else {
      return nil
    }

    guard let secondsPerUnit = unit.secondsPerUnit else {
      return wholeDate
    }

    return wholeDate.addingTimeInterval(fraction * secondsPerUnit)
  }

  private func difference(from start: Operand, to end: Operand, in unit: Unit) -> Double? {
    switch unit {
    case .month, .year:
      return calendar.dateComponents([unit.calendarComponent], from: start.date, to: end.date)
        .value(for: unit.calendarComponent)
        .map(Double.init)
    case .second, .minute, .hour, .day, .week:
      guard let secondsPerUnit = unit.secondsPerUnit else { return nil }

      if !start.includesTime, !end.includesTime,
        let days = calendar.dateComponents([.day], from: start.date, to: end.date).day
      {
        return Double(days) * 86_400 / secondsPerUnit
      }

      return end.date.timeIntervalSince(start.date) / secondsPerUnit
    }
  }
}

// Each engine has a fixed locale. Retain only the current zone's formatters
// and refresh the default date for inputs without a year at local midnight.
final class CalculatorDateFormatters {
  private let locale: Locale
  private let lock = NSLock()
  private var zoneIdentifier: String?
  private var defaultDate: Date?
  private var parsers: [String: DateFormatter] = [:]
  private var displays: [DateFormatter.Style: DateFormatter] = [:]

  init(locale: Locale) {
    self.locale = locale
  }

  func string(from date: Date, timeStyle: DateFormatter.Style, timeZone: TimeZone) -> String {
    let formatter = lock.withLock {
      refreshZone(timeZone)
      if let cached = displays[timeStyle] { return cached }

      let formatter = DateFormatter()
      formatter.locale = locale
      formatter.timeZone = timeZone
      formatter.dateStyle = .medium
      formatter.timeStyle = timeStyle
      displays[timeStyle] = formatter
      return formatter
    }
    return formatter.string(from: date)
  }

  func date(from text: String, format: String, timeZone: TimeZone, today: Date) -> Date? {
    let formatter = lock.withLock {
      refreshZone(timeZone)
      if defaultDate != today {
        parsers.removeAll()
        defaultDate = today
      }
      if let cached = parsers[format] { return cached }

      var gregorian = Calendar(identifier: .gregorian)
      gregorian.timeZone = timeZone
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.calendar = gregorian
      formatter.timeZone = timeZone
      formatter.isLenient = false
      formatter.defaultDate = today
      formatter.dateFormat = format
      parsers[format] = formatter
      return formatter
    }
    return formatter.date(from: text)
  }

  private func refreshZone(_ timeZone: TimeZone) {
    // Snapshot the identifier because an autoupdating time zone can change in place.
    guard zoneIdentifier != timeZone.identifier else { return }
    zoneIdentifier = timeZone.identifier
    parsers.removeAll()
    displays.removeAll()
  }
}
