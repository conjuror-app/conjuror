import AppKit
import Foundation
import Testing

@testable import Conjuror

@MainActor
@Suite("Clipboard history store")
struct ClipboardHistoryStoreTests {
  @Test("Copying text again moves it to the top without duplicating it")
  func testDuplicateMovesToTop() {
    let clock = TestClock()
    let store = ClipboardHistoryStore(directoryURL: nil, now: clock.now)
    let safari = ClipboardSource(name: "Safari", bundleIdentifier: "com.apple.Safari")

    store.record("first", source: safari)
    clock.advance(by: 60)
    store.record("second", source: nil)
    clock.advance(by: 60)
    store.record("first", source: nil)

    #expect(store.items.map(\.text) == ["first", "second"])
    #expect(store.items.first?.source == safari)
    #expect(store.items.first?.lastCopiedAt == clock.date)
  }

  @Test("Keeps content-addressed history across launches with private permissions")
  func testPersistence() throws {
    let directoryURL = temporaryDirectoryURL()
    defer { try? FileManager.default.removeItem(at: directoryURL) }

    let store = ClipboardHistoryStore(directoryURL: directoryURL)
    let recorded = try #require(store.record("kept", source: nil))
    store.togglePin(id: recorded.id)

    let reloaded = ClipboardHistoryStore(directoryURL: directoryURL)
    #expect(reloaded.items.map(\.text) == ["kept"])
    #expect(reloaded.items.first?.isPinned == true)

    let entryFile = directoryURL.appendingPathComponent(recorded.id)
      .appendingPathComponent("entry.json")
    let permissions =
      try FileManager.default.attributesOfItem(atPath: entryFile.path)[
        .posixPermissions
      ] as? Int
    #expect(permissions == 0o600)
  }

  @Test("Migrates legacy clipboard-history.json into content-addressed directory")
  func testLegacyMigration() throws {
    let root = temporaryDirectoryURL()
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    let legacyURL = root.appendingPathComponent("clipboard-history.json")
    let directoryURL = root.appendingPathComponent("clipboard", isDirectory: true)
    let legacyJSON = """
      [
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "text": "migrated item",
          "source": { "name": "Notes", "bundleIdentifier": "com.apple.Notes" },
          "lastCopiedAt": 100
        }
      ]
      """
    try Data(legacyJSON.utf8).write(to: legacyURL)

    let store = ClipboardHistoryStore(directoryURL: directoryURL, legacyFileURL: legacyURL)
    #expect(store.items.map(\.text) == ["migrated item"])
    #expect(!FileManager.default.fileExists(atPath: legacyURL.path))
    #expect(
      ClipboardHistoryStore(directoryURL: directoryURL).items.map(\.text) == ["migrated item"]
    )
  }

  @Test("Clearing history deletes its directory")
  func testRemoveAll() {
    let directoryURL = temporaryDirectoryURL()
    defer { try? FileManager.default.removeItem(at: directoryURL) }

    let store = ClipboardHistoryStore(directoryURL: directoryURL)
    store.record("gone", source: nil)
    store.removeAll()

    #expect(store.items.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: directoryURL.path))
  }

  @Test("Removes expired unpinned items while preserving pinned items")
  func testRetentionPreservesPinned() throws {
    let clock = TestClock()
    let store = ClipboardHistoryStore(directoryURL: nil, now: clock.now)

    let pinned = try #require(store.record("pinned", source: nil))
    store.togglePin(id: pinned.id)
    store.record("old", source: nil)
    clock.advance(by: 2 * 24 * 60 * 60)
    store.record("new", source: nil)
    store.setRetention(.day)

    #expect(store.items.map(\.text) == ["new", "pinned"])
  }

  @Test("Keeps only the newest items past the limit")
  func testItemLimit() {
    let store = ClipboardHistoryStore(directoryURL: nil)

    for index in 0...ClipboardHistoryStore.maximumItemCount {
      store.record("item \(index)", source: nil)
    }

    #expect(store.items.count == ClipboardHistoryStore.maximumItemCount)
    #expect(store.items.first?.text == "item \(ClipboardHistoryStore.maximumItemCount)")
    #expect(store.items.last?.text == "item 1")
  }

  @Test("Classifies text, links, emails, hex colors, files, and images")
  func testSemanticClassification() throws {
    let store = ClipboardHistoryStore(directoryURL: nil)

    let colorItem = try #require(store.record("#FF723E", source: nil))
    #expect(colorItem.kind == .colors)
    #expect(colorItem.color == ClipboardColor(red: 255, green: 114, blue: 62))

    let linkItem = try #require(store.record("https://example.com/path", source: nil))
    #expect(linkItem.kind == .links)
    #expect(linkItem.preview == "example.com/path")

    let emailItem = try #require(store.record("studio@example.com", source: nil))
    #expect(emailItem.kind == .emails)

    let filesItem = try #require(store.record(.files(["/tmp/a.txt", "/tmp/b.txt"]), source: nil))
    #expect(filesItem.kind == .files)
    #expect(filesItem.preview == "2 files")

    let pngData = makeTestPNGData()
    let imageItem = try #require(
      store.record(.image(formatType: "public.png", data: pngData), source: nil)
    )
    #expect(imageItem.kind == .images)
    #expect(imageItem.preview == "Image.png")
  }

  @Test("Preserves pinned state and OCR text when the same image is copied again")
  func testReCopyPreservesPinAndOCR() throws {
    let store = ClipboardHistoryStore(directoryURL: nil)
    let pngData = makeTestPNGData()
    let first = try #require(
      store.record(.image(formatType: "public.png", data: pngData), source: nil)
    )
    store.togglePin(id: first.id)
    store.setOCRText("Hello from screenshot", for: first.id)

    let second = try #require(
      store.record(.image(formatType: "public.png", data: pngData), source: nil)
    )
    #expect(second.id == first.id)
    #expect(second.isPinned)
    #expect(second.ocrText == "Hello from screenshot")
  }

  private func temporaryDirectoryURL() -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
  }

  private func makeTestPNGData() -> Data {
    let image = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: 4,
      pixelsHigh: 4,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    )!
    return image.representation(using: .png, properties: [:])!
  }
}

final class TestClock {
  private(set) var date = Date(timeIntervalSince1970: 1_800_000_000)

  func now() -> Date { date }

  func advance(by interval: TimeInterval) {
    date += interval
  }
}
