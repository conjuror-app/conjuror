import AppKit
import ApplicationServices
import Carbon.HIToolbox

@MainActor
protocol ClipboardPasting {
  var canPaste: Bool { get }

  func paste(targetPID: pid_t?, expectedChangeCount: Int?)
  func insertText(_ text: String, targetPID: pid_t?)
}

struct KeystrokeClipboardPaster: ClipboardPasting {
  private static let activationTimeout: Duration = .milliseconds(500)
  private static let activationPollInterval: Duration = .milliseconds(20)
  private static let settleDelay: Duration = .milliseconds(50)
  private static let maximumUnicodeChunkLength = 64

  static func requestAccess() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }

  nonisolated static func canDeliverPaste(
    frontmostPID: pid_t?,
    targetPID: pid_t?,
    currentChangeCount: Int,
    expectedChangeCount: Int?
  ) -> Bool {
    if let expectedChangeCount, currentChangeCount != expectedChangeCount {
      return false
    }

    return canDeliverText(frontmostPID: frontmostPID, targetPID: targetPID)
  }

  nonisolated static func canDeliverText(
    frontmostPID: pid_t?,
    targetPID: pid_t?
  ) -> Bool {
    guard let targetPID else { return true }

    return frontmostPID == targetPID
  }

  private static func postCommandV(to targetPID: pid_t?) {
    let source = CGEventSource(stateID: .privateState)
    let keyCode = CGKeyCode(kVK_ANSI_V)

    for isKeyDown in [true, false] {
      guard
        let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isKeyDown)
      else { continue }
      event.flags = .maskCommand
      post(event, to: targetPID)
    }
  }

  private static func postUnicodeText(_ text: String, to targetPID: pid_t?) {
    let utf16Units = Array(text.utf16)
    guard !utf16Units.isEmpty else { return }

    let source = CGEventSource(stateID: .privateState)
    var offset = 0

    while offset < utf16Units.count {
      let end = min(offset + maximumUnicodeChunkLength, utf16Units.count)
      let chunk = Array(utf16Units[offset..<end])
      offset = end

      for isKeyDown in [true, false] {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isKeyDown)
        else { continue }
        chunk.withUnsafeBufferPointer { buffer in
          guard let baseAddress = buffer.baseAddress else { return }
          event.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: baseAddress)
        }
        post(event, to: targetPID)
      }
    }
  }

  private static func post(_ event: CGEvent, to targetPID: pid_t?) {
    if let targetPID {
      event.postToPid(targetPID)
    } else {
      event.post(tap: .cghidEventTap)
    }
  }

  var canPaste: Bool { AXIsProcessTrusted() }

  func paste(targetPID: pid_t?, expectedChangeCount: Int?) {
    Task { @MainActor in
      await waitForTargetApplication(targetPID: targetPID)

      guard
        Self.canDeliverPaste(
          frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
          targetPID: targetPID,
          currentChangeCount: NSPasteboard.general.changeCount,
          expectedChangeCount: expectedChangeCount
        )
      else { return }

      Self.postCommandV(to: targetPID)
    }
  }

  func insertText(_ text: String, targetPID: pid_t?) {
    Task { @MainActor in
      await waitForTargetApplication(targetPID: targetPID)

      guard
        Self.canDeliverText(
          frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
          targetPID: targetPID
        )
      else { return }

      Self.postUnicodeText(text, to: targetPID)
    }
  }

  private func waitForTargetApplication(targetPID: pid_t?) async {
    var waited = Duration.zero

    while waited < Self.activationTimeout {
      let frontmost = NSWorkspace.shared.frontmostApplication
      if let targetPID {
        if frontmost?.processIdentifier == targetPID { break }
      } else if frontmost != .current {
        break
      }

      try? await Task.sleep(for: Self.activationPollInterval)
      waited += Self.activationPollInterval
    }

    try? await Task.sleep(for: Self.settleDelay)
  }
}
