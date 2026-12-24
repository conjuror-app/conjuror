import Foundation
import Testing

@testable import Conjuror

@Suite("App directories")
struct AppDirectoriesTests {
  @Test("Application Support uses the bundle identifier when available")
  func testApplicationSupportUsesBundleIdentifier() throws {
    let url = try #require(
      AppDirectories.applicationSupport(bundleIdentifier: "dev.tombell.conjuror.dev")
    )

    #expect(url.lastPathComponent == "dev.tombell.conjuror.dev")
  }

  @Test("Application Support falls back to Conjuror when bundle identifier is missing or empty")
  func testApplicationSupportFallsBackToAppName() throws {
    let nilURL = try #require(AppDirectories.applicationSupport(bundleIdentifier: nil))
    let emptyURL = try #require(AppDirectories.applicationSupport(bundleIdentifier: ""))

    #expect(nilURL.lastPathComponent == "Conjuror")
    #expect(emptyURL.lastPathComponent == "Conjuror")
  }

  @Test("Shortcuts cache and clipboard history share the same Application Support directory")
  @MainActor
  func testShortcutsAndClipboardShareDirectory() throws {
    let bundleID = "dev.tombell.conjuror"
    let shortcutsURL = try #require(ShortcutCatalog.defaultCacheURL(bundleIdentifier: bundleID))
    let clipboardURL = try #require(
      ClipboardHistoryStore.defaultDirectoryURL(bundleIdentifier: bundleID)
    )
    let legacyURL = try #require(ClipboardHistoryStore.legacyFileURL(bundleIdentifier: bundleID))

    #expect(shortcutsURL.deletingLastPathComponent() == clipboardURL.deletingLastPathComponent())
    #expect(shortcutsURL.deletingLastPathComponent() == legacyURL.deletingLastPathComponent())
    #expect(shortcutsURL.deletingLastPathComponent().lastPathComponent == bundleID)
    #expect(shortcutsURL.lastPathComponent == "Shortcuts-v2.json")
    #expect(clipboardURL.lastPathComponent == "clipboard")
    #expect(legacyURL.lastPathComponent == "clipboard-history.json")
  }
}
