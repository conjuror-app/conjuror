import AppKit
import SwiftUI
import Testing

@testable import Conjuror

@Suite("Launcher Window Controller")
struct LauncherWindowControllerTests {
  @MainActor
  @Test("Height changes resize after the current update")
  func testDeferredResize() async throws {
    let controller = makeController()
    defer { controller.hide() }
    let window = try #require(controller.window)
    let hostingController = try #require(
      window.contentViewController as? NSHostingController<LauncherView>
    )
    hostingController.sizingOptions = []
    let initialFrame = window.frame

    hostingController.rootView.onHeightChange(140)
    hostingController.rootView.onHeightChange(180)

    #expect(window.frame == initialFrame)
    await finishPendingWindowUpdates()
    #expect(
      window.frame.size == LauncherLayout(appearance: .standard).windowSize(contentHeight: 180)
    )
  }

  @MainActor
  @Test("Hiding releases content without animation or queued resizing")
  func testHideDiscardsPendingResizes() async throws {
    let controller = makeController()
    defer { controller.hide() }
    let window = try #require(controller.window)
    let hostingController = try #require(
      window.contentViewController as? NSHostingController<LauncherView>
    )
    window.orderBack(nil)
    #expect(window.isVisible)
    let initialFrame = window.frame

    hostingController.rootView.onHeightChange(180)
    controller.hide()
    hostingController.rootView.onHeightChange(240)

    #expect(window.animationBehavior == .none)
    #expect(!window.isVisible)
    #expect(window.contentViewController == nil)
    await finishPendingWindowUpdates()
    #expect(window.frame == initialFrame)
    #expect(!window.isVisible)
  }

  @MainActor
  private func makeController() -> LauncherWindowController {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    let hotKeys = HotKeyStore(settingsStore: settings, onHotKeyPressed: { _ in })

    return LauncherWindowController(
      store: LauncherStore(settingsStore: settings),
      settingsStore: settings,
      hotKeyStore: hotKeys,
      onHide: { _ in },
      onOpenSettings: {}
    )
  }

  @MainActor
  private func finishPendingWindowUpdates() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        continuation.resume()
      }
    }
  }
}
