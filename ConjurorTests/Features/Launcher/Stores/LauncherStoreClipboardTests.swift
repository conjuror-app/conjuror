import Foundation
import Testing

@testable import Conjuror

@MainActor
extension LauncherStoreTests {

  @Test("Clipboard search matches every word and keeps the newest first")
  func testClipboardSearch() {
    let history = ClipboardHistoryStore(fileURL: nil)
    history.record("git push origin main", source: nil)
    history.record("Café opening hours", source: nil)
    history.record("git pull origin main", source: nil)
    let store = makeClipboardStore(history: history)

    store.updateQuery("#origin GIT")
    #expect(
      store.filteredClipboardItems.map(\.text) == ["git pull origin main", "git push origin main"]
    )

    store.query = "cafe"
    #expect(store.filteredClipboardItems.map(\.text) == ["Café opening hours"])
  }

  @Test("New copies appear while clipboard history is open")
  func testClipboardUpdatesLive() {
    let history = ClipboardHistoryStore(fileURL: nil)
    let store = makeClipboardStore(history: history)
    store.updateQuery("#")

    history.record("fresh", source: nil)

    #expect(store.filteredClipboardItems.map(\.text) == ["fresh"])
    #expect(
      store.selectedResultID == store.filteredClipboardItems.first.map { .clipboardItem($0.id) }
    )
  }

  @Test("Return pastes the selected item and moves it to the top")
  func testPasteClipboardItem() {
    let history = ClipboardHistoryStore(fileURL: nil)
    history.record("older", source: nil)
    history.record("newer", source: nil)
    let clipboard = RecordingClipboard()
    let paster = ClipboardPasterStub()
    var events = [LauncherEvent]()
    let store = makeClipboardStore(
      history: history,
      writeToClipboard: clipboard.write,
      paster: paster,
      onEvent: { events.append($0) }
    )
    store.updateQuery("#")
    store.moveSelection(.down)

    store.openSelectedResult()

    #expect(clipboard.text == "older")
    #expect(paster.pasteCount == 1)
    #expect(events == [.clipboardItemPasted])
    #expect(history.items.first?.text == "older")
    #expect(store.mode == .applications)
    #expect(store.selectedResultID == nil)
  }

  @Test("Return only copies when Conjuror can't send keystrokes")
  func testCopyWithoutAccessibility() {
    let history = ClipboardHistoryStore(fileURL: nil)
    history.record("text", source: nil)
    let clipboard = RecordingClipboard()
    let paster = ClipboardPasterStub(canPaste: false)
    var events = [LauncherEvent]()
    let store = makeClipboardStore(
      history: history,
      writeToClipboard: clipboard.write,
      paster: paster,
      onEvent: { events.append($0) }
    )
    store.updateQuery("#")

    store.openSelectedResult()

    #expect(clipboard.text == "text")
    #expect(paster.pasteCount == 0)
    #expect(events == [.clipboardItemCopied])
  }

  @Test("Command-Return copies without pasting")
  func testCommandReturnCopies() {
    let history = ClipboardHistoryStore(fileURL: nil)
    history.record("text", source: nil)
    let clipboard = RecordingClipboard()
    let paster = ClipboardPasterStub()
    let store = makeClipboardStore(
      history: history,
      writeToClipboard: clipboard.write,
      paster: paster
    )
    store.updateQuery("#")

    store.revealSelectedResult()

    #expect(clipboard.text == "text")
    #expect(paster.pasteCount == 0)
  }

  @Test("Deleting an item selects the one after it")
  func testDeleteClipboardItem() {
    let history = ClipboardHistoryStore(directoryURL: nil)
    for text in ["third", "second", "first"] { history.record(text, source: nil) }
    let store = makeClipboardStore(history: history)
    store.updateQuery("#")
    store.moveSelection(.down)

    store.deleteSelectedClipboardItem()

    #expect(history.items.map(\.text) == ["first", "third"])
    #expect(store.selectedResultID == .clipboardItem(history.items[1].id))
  }

  @Test("Pinning sorts items first and type filter narrows results")
  func testPinningAndTypeFilter() throws {
    let history = ClipboardHistoryStore(directoryURL: nil)
    let color = try #require(history.record("#FF723E", source: nil))
    let link = try #require(
      history.record(
        "https://example.com",
        source: ClipboardSource(name: "Safari", bundleIdentifier: "com.apple.Safari")
      )
    )
    let note = try #require(history.record("plain note", source: nil))
    let store = makeClipboardStore(history: history)
    store.updateQuery("#")

    #expect(store.filteredClipboardItems.map(\.id) == [note.id, link.id, color.id])

    store.select(.clipboardItem(color.id))
    store.togglePinSelectedClipboardItem()
    #expect(store.filteredClipboardItems.map(\.id) == [color.id, note.id, link.id])

    store.setClipboardFilter(.links)
    #expect(store.filteredClipboardItems.map(\.id) == [link.id])

    store.setClipboardFilter(.all)
    store.query = "safari"
    #expect(store.filteredClipboardItems.map(\.id) == [link.id])
  }

  @Test("Shift-Return pastes text items as plain text")
  func testPasteAsPlainText() throws {
    let history = ClipboardHistoryStore(directoryURL: nil)
    let rtf = Data("{\\rtf1 hello}".utf8)
    _ = try #require(history.record(.text("hello", formats: ["public.rtf": rtf]), source: nil))
    var restoredPlainFlags = [Bool]()
    let paster = ClipboardPasterStub()
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setClipboardHistoryEnabled(true)
    let store = LauncherStore(
      settingsStore: settings,
      restoreClipboardItem: { _, plainOnly in
        restoredPlainFlags.append(plainOnly)
        return 10
      },
      clipboardHistory: history,
      clipboardPaster: paster
    )
    store.updateQuery("#")

    store.pasteSelectedClipboardItemAsPlainText()

    #expect(restoredPlainFlags == [true])
    #expect(paster.pasteCount == 1)
    #expect(paster.lastExpectedChangeCount == 10)
  }

  @Test(
    "Failed pasteboard restoration does not send paste, bump timestamp, or leave clipboard mode"
  )
  func testFailedRestorationDoesNotPaste() throws {
    let clock = TestClock()
    let history = ClipboardHistoryStore(directoryURL: nil, now: clock.now)
    let first = try #require(history.record("first", source: nil))
    clock.advance(by: 60)
    _ = try #require(history.record("second", source: nil))

    let paster = ClipboardPasterStub()
    var events = [LauncherEvent]()
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setClipboardHistoryEnabled(true)
    let store = LauncherStore(
      settingsStore: settings,
      restoreClipboardItem: { _, _ in nil },
      clipboardHistory: history,
      clipboardPaster: paster,
      onEvent: { events.append($0) }
    )
    store.updateQuery("#")
    store.select(.clipboardItem(first.id))

    store.openSelectedResult()

    #expect(paster.pasteCount == 0)
    #expect(events.isEmpty)
    #expect(store.mode == .clipboard)
    #expect(store.actionErrorMessage != nil)
    #expect(history.items.first?.text == "second")
  }

  private func makeClipboardStore(
    history: ClipboardHistoryStore,
    writeToClipboard: @escaping @MainActor (String) -> Void = { _ in },
    paster: ClipboardPasterStub = ClipboardPasterStub(),
    onEvent: @escaping (LauncherEvent) -> Void = { _ in }
  ) -> LauncherStore {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setClipboardHistoryEnabled(true)

    return makeStore(
      settingsStore: settings,
      writeToClipboard: writeToClipboard,
      clipboardHistory: history,
      clipboardPaster: paster,
      onEvent: onEvent
    )
  }
}

@MainActor
final class ClipboardPasterStub: ClipboardPasting {
  let canPaste: Bool
  private(set) var pasteCount = 0
  private(set) var lastPasteTargetPID: pid_t?
  private(set) var lastExpectedChangeCount: Int?
  private(set) var insertedTexts = [String]()
  private(set) var lastInsertTargetPID: pid_t?

  init(canPaste: Bool = true) {
    self.canPaste = canPaste
  }

  func paste(targetPID: pid_t?, expectedChangeCount: Int?) {
    pasteCount += 1
    lastPasteTargetPID = targetPID
    lastExpectedChangeCount = expectedChangeCount
  }

  func insertText(_ text: String, targetPID: pid_t?) {
    insertedTexts.append(text)
    lastInsertTargetPID = targetPID
  }
}
