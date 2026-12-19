import Foundation

struct CalculatorQuantityEvaluator {
  let locale: Locale

  func evaluate(_ expression: String) -> CalculatorResult? {
    guard let tokens = CalculatorQuantityLexer.tokenize(expression) else {
      return nil
    }

    var parser = CalculatorQuantityParser(tokens: tokens)

    guard let evaluation = parser.parse(), evaluation.value.isFinite else {
      return nil
    }

    let formatter = CalculatorNumberFormatter(locale: locale)

    let sourceDisplay = formatter.string(from: evaluation.sourceValue, usesGroupingSeparator: true)
    let displayValue = formatter.string(from: evaluation.value, usesGroupingSeparator: true)
    let copyValue = formatter.string(from: evaluation.value, usesGroupingSeparator: false)

    return CalculatorResult(
      expression: expression,
      display: displayValue,
      copyText: copyValue + " " + evaluation.targetUnit.symbol,
      sourceDisplay: sourceDisplay,
      targetBadge: evaluation.targetUnit.symbol
    )
  }
}
