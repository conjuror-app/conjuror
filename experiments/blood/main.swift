import Foundation

let now = ISO8601DateFormatter().date(from: "2024-02-29T15:30:00Z")!
let engine = CalculatorEngine(
  locale: Locale(identifier: "en_US_POSIX"),
  localeCurrencyCode: "GBP",
  currentDate: { now },
  currentTimeZone: { TimeZone(secondsFromGMT: 0)! }
)
let rates = CurrencyRates(
  base: "USD", rates: ["EUR": 0.8, "GBP": 0.5, "JPY": 100, "CAD": 1.25], fetchedAt: now
)
for expression in CommandLine.arguments.dropFirst() {
  print(engine.evaluate(expression, currencyRates: rates)?.copyText ?? "nil")
}
