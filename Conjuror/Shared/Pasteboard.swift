import AppKit

@MainActor
enum Pasteboard {
  @discardableResult
  static func write(_ text: String) -> Int {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)

    return pasteboard.changeCount
  }

  static func writeIgnoringResult(_ text: String) {
    _ = write(text)
  }
}
