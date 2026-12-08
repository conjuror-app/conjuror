import Foundation

struct CalculatorFormattingOptions: Equatable, Sendable {
  static let compact = CalculatorFormattingOptions()

  let localeIdentifier: String

  init(localeIdentifier: String = Locale.current.identifier) {
    self.localeIdentifier = localeIdentifier
  }
}
