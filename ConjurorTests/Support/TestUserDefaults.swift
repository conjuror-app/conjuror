import Foundation

func makeTestUserDefaults() -> UserDefaults {
  TestUserDefaults(suiteName: "ConjurorTests.\(UUID().uuidString)")!
}

private final class TestUserDefaults: UserDefaults {
  private let domain: String

  override init?(suiteName: String?) {
    guard let suiteName else { return nil }
    domain = suiteName
    super.init(suiteName: suiteName)
  }

  deinit {
    removePersistentDomain(forName: domain)
  }
}
