import AppKit
import ApplicationServices
import Foundation

enum WindowLayout: Equatable, Sendable {
  case leftHalf
  case rightHalf
  case center
  case maximize

  var resizesWindow: Bool {
    self != .center
  }
}

enum WindowManagerError: LocalizedError, Equatable {
  case accessibilityPermissionDenied
  case noActiveApplication
  case noFocusedWindow
  case windowIsFullScreen
  case unreadableFrame
  case windowNotResizable
  case moveFailed

  var errorDescription: String? {
    switch self {
    case .accessibilityPermissionDenied:
      "Allow Conjuror in System Settings › Privacy & Security › Accessibility."
    case .noActiveApplication:
      "No active application window to move."
    case .noFocusedWindow:
      "The active application has no focused window."
    case .windowIsFullScreen:
      "Exit full screen before moving this window."
    case .unreadableFrame:
      "Couldn’t read the window’s current position."
    case .windowNotResizable:
      "This window cannot be resized."
    case .moveFailed:
      "Couldn’t move or resize this window."
    }
  }
}

@MainActor
enum WindowManager {
  nonisolated static func axVisibleFrame(
    forAppKitVisibleFrame visibleFrame: CGRect,
    primaryScreenHeight: CGFloat
  ) -> CGRect {
    CGRect(
      x: visibleFrame.origin.x,
      y: primaryScreenHeight - visibleFrame.origin.y - visibleFrame.size.height,
      width: visibleFrame.size.width,
      height: visibleFrame.size.height
    )
  }

  nonisolated static func bestVisibleArea(
    forWindowFrame frame: CGRect,
    among areas: [CGRect]
  ) -> CGRect? {
    guard !areas.isEmpty else { return nil }

    var bestArea = areas[0]
    var bestOverlap: CGFloat = -1

    for area in areas {
      let intersection = frame.intersection(area)
      let overlap = intersection.isNull ? 0 : intersection.width * intersection.height
      if overlap >= bestOverlap {
        bestOverlap = overlap
        bestArea = area
      }
    }

    return bestArea
  }

  nonisolated static func targetFrame(
    for layout: WindowLayout,
    currentFrame: CGRect,
    visibleArea: CGRect
  ) -> CGRect {
    let halfWidth = floor(visibleArea.width / 2)

    switch layout {
    case .leftHalf:
      return CGRect(
        x: visibleArea.origin.x,
        y: visibleArea.origin.y,
        width: halfWidth,
        height: visibleArea.height
      )
    case .rightHalf:
      return CGRect(
        x: visibleArea.origin.x + halfWidth,
        y: visibleArea.origin.y,
        width: visibleArea.width - halfWidth,
        height: visibleArea.height
      )
    case .center:
      return CGRect(
        x: visibleArea.origin.x + round((visibleArea.width - currentFrame.width) / 2),
        y: visibleArea.origin.y + round((visibleArea.height - currentFrame.height) / 2),
        width: currentFrame.width,
        height: currentFrame.height
      )
    case .maximize:
      return visibleArea
    }
  }

  static func moveFocusedWindow(of targetPID: pid_t?, to layout: WindowLayout) throws {
    let options =
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else {
      throw WindowManagerError.accessibilityPermissionDenied
    }

    let resolvedPID =
      targetPID
      ?? NSWorkspace.shared.frontmostApplication.flatMap {
        $0 == .current ? nil : $0.processIdentifier
      }

    guard let resolvedPID, resolvedPID > 0 else {
      throw WindowManagerError.noActiveApplication
    }

    let appElement = AXUIElementCreateApplication(resolvedPID)
    AXUIElementSetMessagingTimeout(appElement, 0.25)

    var focusedWindowValue: CFTypeRef?
    let windowStatus = AXUIElementCopyAttributeValue(
      appElement,
      kAXFocusedWindowAttribute as CFString,
      &focusedWindowValue
    )
    guard windowStatus == .success, let focusedWindowValue else {
      throw WindowManagerError.noFocusedWindow
    }

    let window = focusedWindowValue as! AXUIElement
    AXUIElementSetMessagingTimeout(window, 0.25)

    var fullScreenValue: CFTypeRef?
    if AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &fullScreenValue)
      == .success,
      let isFullScreen = fullScreenValue as? Bool,
      isFullScreen
    {
      throw WindowManagerError.windowIsFullScreen
    }

    guard let currentFrame = readFrame(of: window) else {
      throw WindowManagerError.unreadableFrame
    }

    guard let primaryHeight = NSScreen.screens.first?.frame.height else {
      throw WindowManagerError.moveFailed
    }

    let visibleAreas = NSScreen.screens.map {
      axVisibleFrame(forAppKitVisibleFrame: $0.visibleFrame, primaryScreenHeight: primaryHeight)
    }
    guard let area = bestVisibleArea(forWindowFrame: currentFrame, among: visibleAreas) else {
      throw WindowManagerError.moveFailed
    }

    let target = targetFrame(for: layout, currentFrame: currentFrame, visibleArea: area)

    if layout.resizesWindow {
      var isSettable: DarwinBoolean = false
      let settableStatus = AXUIElementIsAttributeSettable(
        window,
        kAXSizeAttribute as CFString,
        &isSettable
      )
      guard settableStatus == .success, isSettable.boolValue else {
        throw WindowManagerError.windowNotResizable
      }

      guard setSize(target.size, on: window) else {
        throw WindowManagerError.moveFailed
      }
    }

    guard setPosition(target.origin, on: window) else {
      throw WindowManagerError.moveFailed
    }

    if layout.resizesWindow, !setSize(target.size, on: window) {
      throw WindowManagerError.moveFailed
    }
  }

  private static func readFrame(of window: AXUIElement) -> CGRect? {
    var positionValue: CFTypeRef?
    var sizeValue: CFTypeRef?

    guard
      AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue)
        == .success,
      AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
      let positionValue,
      let sizeValue
    else { return nil }

    var origin = CGPoint.zero
    var size = CGSize.zero
    guard
      AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin),
      AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
    else { return nil }

    return CGRect(origin: origin, size: size)
  }

  private static func setPosition(_ origin: CGPoint, on window: AXUIElement) -> Bool {
    var mutableOrigin = origin
    guard let value = AXValueCreate(.cgPoint, &mutableOrigin) else { return false }
    return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) == .success
  }

  private static func setSize(_ size: CGSize, on window: AXUIElement) -> Bool {
    var mutableSize = size
    guard let value = AXValueCreate(.cgSize, &mutableSize) else { return false }
    return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) == .success
  }
}
