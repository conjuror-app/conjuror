// Appended to the Swift fixture setup from the Blood experiment.
func medianMicroseconds(_ count: Int, _ work: () throws -> Int) rethrows -> Double {
  let expected = try work()
  var samples = [Double]()
  var passes = 1
  while samples.count < 9 {
    let start = DispatchTime.now().uptimeNanoseconds
    var total = 0
    for _ in 0..<passes { total &+= try work() }
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    precondition(total == expected &* passes)
    if samples.isEmpty && elapsed < 20_000_000 { passes *= 2; continue }
    samples.append(Double(elapsed) / Double(passes * count) / 1000)
  }
  return samples.sorted()[4]
}

@MainActor func runBridge() throws {
  precondition(blood_thread_enter() == 0)
  defer { blood_thread_leave() }
  do {
    _ = try BloodCalculator(snapshot: Data("{}".utf8))
    fatalError("Accepted incomplete context")
  } catch BloodCalculator.Failure.context {}
  let snapshot = try encoder.encode(context)
  let bridge = try BloodCalculator(snapshot: snapshot)
  let later = now.addingTimeInterval(3600)
  let updated = CalculatorEngine(locale: locale, currentDate: { later }, currentTimeZone: { zone })
  let probe = "1 hour from now"
  try bridge.updateClock(later)
  let changed = try bridge.evaluate(probe)
  precondition(changed != nil && changed == updated.evaluate(probe))
  precondition(changed != engine.evaluate(probe))
  try bridge.updateClock(now)
  let inputs = Array(args.dropFirst(3))
  let swift = { (text: String) in engine.evaluate(text, currencyRates: rates) }
  let long = "1" + String(repeating: " ", count: 1024) + "+2"
  for input in inputs + [long, "1+2", "1/0"] {
    let expected = swift(input)
    for json in [false, true] {
      let actual = try bridge.evaluate(input, json: json)
      guard actual == expected else {
        fatalError(
          "Mismatch on \(input.debugDescription), JSON \(json): \(String(describing: actual)) vs \(String(describing: expected))"
        )
      }
    }
  }

  func time(_ evaluate: (String) throws -> CalculatorResult?) rethrows -> Double {
    try medianMicroseconds(inputs.count) {
      var sum = 0
      for input in inputs {
        if let r = try evaluate(input) {
          sum += r.expression.utf8.count + r.display.utf8.count + r.copyText.utf8.count
          sum += r.sourceDisplay?.utf8.count ?? 0
          sum += r.targetBadge?.utf8.count ?? 0
        } else {
          sum += 1
        }
      }
      return sum
    }
  }
  let setup = try medianMicroseconds(1) {
    let temporary = try BloodCalculator(snapshot: snapshot)
    return withExtendedLifetime(temporary) { 1 }
  }
  let tick = try medianMicroseconds(1) {
    try bridge.updateClock(now)
    return 1
  }
  let native = try time { try bridge.evaluate($0) }
  let json = try time { try bridge.evaluate($0, json: true) }
  let baseline = time(swift)
  print(inputs.count, baseline, json, native, setup, tick)
}

try runBridge()
