import AppKit
import Testing

@testable import Conjuror

@MainActor
extension LauncherStoreTests {
  @Test("History keeps the last 30 distinct selections, newest first")
  func testEmojiHistoryLimit() {
    let defaults = makeTestUserDefaults()
    let history = EmojiHistoryStore(userDefaults: defaults)
    let emoji = Array(Emoji.catalog.prefix(31))
    for item in emoji { history.record(item) }
    history.record(emoji[1])
    let restored = EmojiHistoryStore(userDefaults: defaults)
    #expect(restored.load() == [emoji[1].value] + emoji.dropFirst(2).reversed().map(\.value))
  }

  @Test("Preferred skin tone replaces tone-capable base emoji")
  func testPreferredSkinTone() {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setPreferredEmojiSkinTone(.mediumDark)
    let store = makeStore(settingsStore: settings)

    store.updateQuery(":waving hand")

    #expect(store.displayedEmoji.first?.value == "👋🏾")
    #expect(!store.displayedEmoji.contains { $0.value == "👋" })
  }

  @Test("Preferred skin tone replaces gendered couple emoji")
  func testCoupleSkinTone() {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setPreferredEmojiSkinTone(.mediumDark)
    let store = makeStore(settingsStore: settings)

    store.updateQuery(":kiss woman man")

    #expect(store.displayedEmoji.first?.value == "👩🏾‍❤️‍💋‍👨🏾")
    #expect(!store.displayedEmoji.contains { $0.value == "👩‍❤️‍💋‍👨" })
  }

  @Test("Colon switches to emoji and filters following text")
  func testEmojiPrefix() {
    let store = makeStore()

    store.updateQuery(":waving hand medium dark")

    #expect(store.mode == .emoji)
    #expect(store.query == "waving hand medium dark")
    #expect(store.filteredEmoji.first?.value == "👋🏾")
  }

  @Test("Horizontal arrows navigate the emoji grid")
  func testHorizontalArrowsNavigateEmojiGrid() {
    let store = makeStore()
    store.updateQuery(":")
    let firstID = store.selectedResultID

    store.moveSelection(.right)
    #expect(store.selectedResultID == .emoji(store.displayedEmoji[1].id))

    store.moveSelection(.left)
    #expect(store.selectedResultID == firstID)
  }

  @Test("Launcher store: Return inserts emoji directly without overwriting the clipboard")
  func testPasteEmoji() {
    let clipboard = RecordingClipboard()
    let history = EmojiHistoryStore(userDefaults: makeTestUserDefaults())
    let paster = ClipboardPasterStub()
    var events = [LauncherEvent]()
    let store = makeStore(
      writeToClipboard: clipboard.write,
      emojiHistory: history,
      clipboardPaster: paster,
      onEvent: { events.append($0) }
    )
    store.prepareForActivation(mode: .emoji, targetProcessIdentifier: 4242)
    store.updateQuery(":face with tears of joy")

    store.openSelectedResult()

    #expect(clipboard.text == nil)
    #expect(paster.pasteCount == 0)
    #expect(paster.insertedTexts == ["😂"])
    #expect(paster.lastInsertTargetPID == 4242)
    #expect(events == [.emojiPasted])
    #expect(history.load().first == "😂")
    #expect(store.mode == .applications)
    #expect(store.selectedResultID == nil)
  }

  @Test("Launcher store: Return only copies emoji when Conjuror can't send keystrokes")
  func testCopyEmojiWithoutAccessibility() {
    let clipboard = RecordingClipboard()
    let history = EmojiHistoryStore(userDefaults: makeTestUserDefaults())
    let paster = ClipboardPasterStub(canPaste: false)
    var events = [LauncherEvent]()
    let store = makeStore(
      writeToClipboard: clipboard.write,
      emojiHistory: history,
      clipboardPaster: paster,
      onEvent: { events.append($0) }
    )
    store.updateQuery(":face with tears of joy")

    store.openSelectedResult()

    #expect(clipboard.text == "😂")
    #expect(paster.pasteCount == 0)
    #expect(events == [.emojiCopied])
    #expect(history.load().first == "😂")
  }

  @Test("Launcher store: Command-Return copies emoji without pasting")
  func testCommandReturnCopiesEmoji() {
    let clipboard = RecordingClipboard()
    let paster = ClipboardPasterStub()
    var events = [LauncherEvent]()
    let store = makeStore(
      writeToClipboard: clipboard.write,
      clipboardPaster: paster,
      onEvent: { events.append($0) }
    )
    store.updateQuery(":face with tears of joy")

    store.revealSelectedResult()

    #expect(clipboard.text == "😂")
    #expect(paster.pasteCount == 0)
    #expect(events == [.emojiCopied])
  }

  @Test("Cycling skin tone updates the selected emoji in place and inserts the cycled tone")
  func testCycleSelectedEmojiSkinTone() {
    let paster = ClipboardPasterStub()
    let store = makeStore(clipboardPaster: paster)
    store.updateQuery(":waving hand")
    #expect(store.selectedEmoji?.value == "👋")

    store.cycleSelectedEmojiSkinTone()
    #expect(store.selectedEmoji?.value == "👋🏻")

    store.cycleSelectedEmojiSkinTone()
    #expect(store.selectedEmoji?.value == "👋🏼")

    store.openSelectedResult()
    #expect(paster.insertedTexts == ["👋🏼"])
  }

  @Test("Direct skin-toned emoji glyph lookup preserves the exact glyph")
  func testDirectSkinTonedGlyphLookup() {
    let store = makeStore()
    store.updateQuery(":👋🏽")

    #expect(store.displayedEmoji.map(\.value) == ["👋🏽"])
  }

  @Test("Skin-tone cycling keeps displayed emoji IDs unique")
  func testSkinToneCyclingMaintainsUniqueIDs() {
    let store = makeStore()
    store.updateQuery(":waving hand skin tone")
    store.cycleSelectedEmojiSkinTone()

    let ids = store.displayedEmoji.map(\.id)
    #expect(Set(ids).count == ids.count)
  }
}
