import Foundation

struct CalculatorQuantityEvaluator {
  let numbers: CalculatorNumberFormatter

  func evaluate(_ expression: String) -> CalculatorResult? {
    guard let tokens = CalculatorQuantityLexer.tokenize(expression) else {
      return nil
    }

    var parser = CalculatorQuantityParser(tokens: tokens)

    guard let evaluation = parser.parse(), evaluation.value.isFinite else {
      return nil
    }

    let result = numbers.number(evaluation.value)

    return CalculatorResult(
      expression: expression,
      display: result.display,
      copyText: result.copyText + " " + evaluation.targetUnit.symbol,
      sourceDisplay: numbers.number(evaluation.sourceValue).display,
      targetBadge: evaluation.targetUnit.symbol
    )
  }
}
