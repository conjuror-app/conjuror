#if DEBUG
import Foundation

// Real suites leave an empty file in ~/Library/Preferences, even after their domain is
// removed, so keep the values in memory.
final class InMemoryUserDefaults: UserDefaults {
  static func make() -> UserDefaults {
    InMemoryUserDefaults(suiteName: "InMemory.\(UUID().uuidString)")!
  }

  private var values = [String: Any]()

  override func object(forKey key: String) -> Any? {
    values[key]
  }

  override func set(_ value: Any?, forKey key: String) {
    values[key] = value.map(Self.stored)
  }

  override func set(_ value: Bool, forKey key: String) {
    set(value as Any?, forKey: key)
  }

  override func set(_ value: Int, forKey key: String) {
    set(value as Any?, forKey: key)
  }

  override func set(_ value: Double, forKey key: String) {
    set(value as Any?, forKey: key)
  }

  override func removeObject(forKey key: String) {
    values[key] = nil
  }

  // Property lists turn values into the types a real suite returns.
  private static func stored(_ value: Any) -> Any {
    let data = try! PropertyListSerialization.data(
      fromPropertyList: [value],
      format: .binary,
      options: 0
    )
    let list = try! PropertyListSerialization.propertyList(from: data, format: nil) as! [Any]
    return list[0]
  }
}
#endif
