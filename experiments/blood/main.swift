import Foundation

// Foundation supplies platform metadata only. Both engines receive the same input snapshot.
struct Transition: Codable {
  let at: Int
  let before: Int
  let after: Int
}

struct Context: Codable {
  var transitions: [Transition]
  let now: String
  let zone: String?
  var offset: Int
  var badge: String
  var zones: [String: Int]
  let currency: String
  let base: String
  let rates: [String: Double]
  var precision: [String: Int]
}

let args = CommandLine.arguments
let decoder = JSONDecoder()
let encoder = JSONEncoder()
var context = try decoder.decode(
  Context.self,
  from: Data(contentsOf: URL(fileURLWithPath: args[1]))
)
guard let now = ISO8601DateFormatter().date(from: context.now),
  let zone = context.zone.map({ TimeZone(identifier: $0) })
    ?? TimeZone(secondsFromGMT: context.offset * 60)
else { fatalError("Invalid date or zone") }
let locale = Locale(identifier: "en_US_POSIX")
context.offset = zone.secondsFromGMT(for: now) / 60
context.badge = zone.abbreviation(for: now) ?? zone.identifier
// Export transitions once per batch, independently of the expressions under test.
var cursor = Date(timeIntervalSince1970: -2_208_988_800)  // 1900-01-01 UTC
let horizon = Date(timeIntervalSince1970: 7_258_118_400)  // 2200-01-01 UTC
context.transitions = []
while let change = zone.nextDaylightSavingTimeTransition(after: cursor), change < horizon {
  context.transitions.append(
    Transition(
      at: Int(change.timeIntervalSince1970),
      before: zone.secondsFromGMT(for: change.addingTimeInterval(-1)) / 60,
      after: zone.secondsFromGMT(for: change) / 60
    )
  )
  cursor = change.addingTimeInterval(1)
}
context.zones = TimeZone.abbreviationDictionary.keys.reduce(into: [:]) { offsets, code in
  if let tz = TimeZone(abbreviation: code) {
    offsets[code] = tz.secondsFromGMT(for: now) / 60
  }
}
for code in [context.base] + Array(context.rates.keys) {
  let formatter = NumberFormatter()
  formatter.locale = locale
  formatter.numberStyle = .currency
  formatter.currencyCode = code
  context.precision[code] = formatter.maximumFractionDigits
}
try encoder.encode(context).write(to: URL(fileURLWithPath: args[2]))

let engine = CalculatorEngine(
  locale: locale,
  localeCurrencyCode: context.currency.isEmpty ? nil : context.currency,
  currentDate: { now },
  currentTimeZone: { zone }
)
let rates =
  context.base.isEmpty
  ? nil
  : CurrencyRates(
    base: context.base,
    rates: context.rates,
    fetchedAt: now
  )
for expression in args.dropFirst(3) {
  let fields = engine.evaluate(expression, currencyRates: rates).map {
    result -> [String: String?] in
    [
      "expression": result.expression, "display": result.display, "copyText": result.copyText,
      "sourceDisplay": result.sourceDisplay, "targetBadge": result.targetBadge,
    ]
  }
  print(String(decoding: try encoder.encode(fields), as: UTF8.self))
}
