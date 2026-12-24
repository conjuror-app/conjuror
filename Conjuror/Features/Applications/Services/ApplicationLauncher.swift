import AppKit

@MainActor
struct ApplicationLauncher {
  func open(_ application: InstalledApplication) async throws {
    if case .systemSettings(let url) = application.launchTarget {
      guard NSWorkspace.shared.open(url) else {
        throw ApplicationLaunchError.settingsURLNotOpened
      }

      return
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true

    _ = try await NSWorkspace.shared.openApplication(
      at: application.url,
      configuration: configuration
    )
  }
}

@MainActor
final class CursorFollower {
  static let shared = CursorFollower()

  private var generation: UInt64 = 0

  func cancel() {
    generation &+= 1
  }

  func followApplication(atPath path: String) {
    generation &+= 1
    let currentGeneration = generation
    let startMouse = NSEvent.mouseLocation
    let deadline = Date().addingTimeInterval(2)

    poll(
      targetPath: path,
      startMouse: startMouse,
      deadline: deadline,
      generation: currentGeneration
    )
  }

  private func poll(
    targetPath: String,
    startMouse: NSPoint,
    deadline: Date,
    generation: UInt64
  ) {
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20)) { [weak self] in
      guard let self, self.generation == generation, Date() < deadline else { return }

      let currentMouse = NSEvent.mouseLocation
      if hypot(currentMouse.x - startMouse.x, currentMouse.y - startMouse.y) > 2 {
        return
      }

      if let frontmost = NSWorkspace.shared.frontmostApplication,
        let frontPath = frontmost.bundleURL?.canonicalFileURL.path,
        frontPath == targetPath
      {
        if let center = Self.frontmostWindowCenter(
          forProcessIdentifier: frontmost.processIdentifier
        ) {
          CGWarpMouseCursorPosition(center)
          CGAssociateMouseAndMouseCursorPosition(1)
          return
        }
      }

      self.poll(
        targetPath: targetPath,
        startMouse: startMouse,
        deadline: deadline,
        generation: generation
      )
    }
  }

  private static func frontmostWindowCenter(forProcessIdentifier pid: pid_t) -> CGPoint? {
    guard
      let windowList = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements],
        kCGNullWindowID
      ) as? [[String: Any]]
    else { return nil }

    for info in windowList {
      guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
        let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0,
        let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
        let bounds = CGRect(dictionaryRepresentation: boundsDict),
        bounds.width > 50, bounds.height > 50
      else { continue }

      if let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == pid {
        return CGPoint(x: bounds.midX, y: bounds.midY)
      }

      break
    }

    return nil
  }
}

private enum ApplicationLaunchError: LocalizedError {
  case settingsURLNotOpened

  var errorDescription: String? {
    "System Settings did not open."
  }
}
