import AppKit

@MainActor
struct ApplicationActivator {
  func toggle(path: String) async throws {
    if let frontmost = NSWorkspace.shared.frontmostApplication,
      frontmost.bundleURL?.canonicalFileURL.path == path
    {
      frontmost.hide()

      return
    }

    guard FileManager.default.fileExists(atPath: path) else {
      throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: path])
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    _ = try await NSWorkspace.shared.openApplication(
      at: URL(fileURLWithPath: path),
      configuration: configuration
    )
  }
}
