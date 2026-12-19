import Testing

@MainActor
@discardableResult
func waitUntil(
  timeout: Duration = .seconds(5),
  sourceLocation: SourceLocation = #_sourceLocation,
  _ condition: () -> Bool
) async -> Bool {
  let deadline = ContinuousClock.now + timeout
  while !condition() {
    guard !Task.isCancelled, ContinuousClock.now < deadline else {
      Issue.record("Condition was not met before the deadline", sourceLocation: sourceLocation)
      return false
    }
    try? await Task.sleep(for: .milliseconds(5))
  }
  return true
}
