import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import Conjuror

@Suite("Launcher Panel")
struct LauncherPanelTests {
  @MainActor
  @Test("The panel routes Tab and Shift-Tab to forward and backward mode cycling")
  func testTabCyclesMode() {
    let panel = makePanel()
    defer { panel.close() }
    var directions: [LauncherKeyboardNavigation.ModeCycleDirection] = []
    panel.onCycleMode = { directions.append($0) }

    panel.sendEvent(keyEvent("\t", keyCode: UInt16(kVK_Tab)))
    panel.sendEvent(keyEvent("\t", keyCode: UInt16(kVK_Tab), modifiers: .shift))
    panel.sendEvent(keyEvent("\t", keyCode: UInt16(kVK_Tab), modifiers: .control))

    panel.sendEvent(keyEvent("\t", keyCode: UInt16(kVK_Tab), modifiers: [.shift, .capsLock]))
    panel.sendEvent(keyEvent("\t", keyCode: UInt16(kVK_Tab), modifiers: .command))
    #expect(directions == [.forward, .backward, .backward])
  }

  @MainActor
  @Test("Clipboard deletion is mode-specific and repeated web search is suppressed")
  func testPanelShortcuts() {
    let panel = makePanel()
    defer { panel.close() }
    var actions = [String]()
    panel.onOpenSettings = { actions.append("settings") }
    panel.onDeleteClipboardItem = { actions.append("delete") }
    panel.onPinClipboardItem = { actions.append("pin") }
    panel.onCycleClipboardFilter = { actions.append("filter") }
    panel.onPasteClipboardPlainText = { actions.append("plain") }
    panel.onCycleEmojiSkinTone = { actions.append("tone") }
    panel.onOpenWebSearch = { actions.append("search") }
    let delete = keyEvent("x", modifiers: .control)
    #expect(!panel.performKeyEquivalent(with: delete))
    panel.handlesClipboardCommands = { true }
    #expect(panel.performKeyEquivalent(with: delete))
    #expect(panel.performKeyEquivalent(with: keyEvent(".", modifiers: .command)))
    #expect(panel.performKeyEquivalent(with: keyEvent("p", modifiers: .command)))
    panel.sendEvent(keyEvent("\r", keyCode: UInt16(kVK_Return), modifiers: .shift))
    panel.handlesEmojiCommands = { true }
    panel.sendEvent(keyEvent("t", modifiers: .option))
    #expect(panel.performKeyEquivalent(with: keyEvent(",", modifiers: [.command, .capsLock])))
    for repeating in [false, true] {
      panel.sendEvent(
        keyEvent("\r", keyCode: UInt16(kVK_Return), modifiers: .option, repeating: repeating)
      )
    }
    #expect(actions == ["delete", "pin", "filter", "plain", "tone", "settings", "search"])
  }

  @MainActor
  @Test("The panel preserves arrow-key navigation")
  func testPanelPreservesArrowKeyNavigation() {
    let panel = makePanel()
    defer { panel.close() }
    var directions: [MoveCommandDirection] = []
    panel.onMoveSelection = { directions.append($0) }

    panel.sendEvent(keyEvent("", keyCode: UInt16(kVK_DownArrow)))

    let editor = RecordingTextView()
    panel.contentView?.addSubview(editor)
    #expect(panel.makeFirstResponder(editor))
    editor.marked = true
    panel.sendEvent(keyEvent("", keyCode: UInt16(kVK_DownArrow)))
    #expect(directions == [.down])
  }

  @MainActor
  @Test(
    "The panel gives Command-Q precedence over the text-editing responder"
  )
  func testCommandQPrecedence() {
    let panel = makePanel()
    defer { panel.close() }
    let textView = RecordingTextView()
    var terminateCount = 0
    panel.onTerminate = { terminateCount += 1 }
    panel.contentView?.addSubview(textView)
    #expect(panel.makeFirstResponder(textView))

    #expect(panel.performKeyEquivalent(with: keyEvent("q", modifiers: .command)))
    #expect(terminateCount == 1)
    #expect(textView.actions.isEmpty)
  }

  @MainActor
  @Test("The panel routes running app commands only while their mode handles them")
  func testRunningApplicationCommands() {
    let panel = makePanel()
    defer { panel.close() }
    let textView = RecordingTextView()
    panel.contentView?.addSubview(textView)
    #expect(panel.makeFirstResponder(textView))
    var handlesCommands = false
    var commands = [RunningApplicationCommand]()
    var terminateCount = 0
    panel.handlesRunningApplicationCommands = { handlesCommands }
    panel.onRunningApplicationCommand = { commands.append($0) }
    panel.onTerminate = { terminateCount += 1 }
    let delete = UInt16(kVK_Delete)

    #expect(!panel.performKeyEquivalent(with: keyEvent("h", modifiers: .command)))
    #expect(!panel.performKeyEquivalent(with: keyEvent("", keyCode: delete, modifiers: .command)))
    #expect(commands.isEmpty)

    handlesCommands = true
    for (characters, keyCode, modifiers): (String, UInt16, NSEvent.ModifierFlags) in [
      ("h", 0, .command),
      ("h", 0, [.command, .option]),
      ("", delete, .command),
      ("", delete, [.command, .option]),
      ("", delete, [.command, .shift]),
      ("r", 0, .command),
    ] {
      #expect(
        panel.performKeyEquivalent(
          with: keyEvent(characters, keyCode: keyCode, modifiers: modifiers)
        )
      )
    }
    #expect(commands == [.hide, .hideOthers, .quit, .forceQuit, .quitAll, .relaunch])

    #expect(panel.performKeyEquivalent(with: keyEvent("q", modifiers: .command)))
    #expect(panel.performKeyEquivalent(with: keyEvent("a", modifiers: .command)))
    #expect(terminateCount == 1)
    #expect(textView.actions == ["selectAll"])

    var revealCount = 0
    panel.onRevealSelection = { revealCount += 1 }
    panel.sendEvent(keyEvent("\r", keyCode: UInt16(kVK_Return), modifiers: .command))

    #expect(revealCount == 1)
    #expect(commands.count == 6)
  }

  @MainActor
  @Test(
    "The panel routes text-editing shortcuts to the active text view"
  )
  func testEditingResponder() {
    let panel = makePanel()
    defer { panel.close() }
    let textView = RecordingTextView()
    panel.contentView?.addSubview(textView)
    #expect(panel.makeFirstResponder(textView))

    for (key, expectedAction) in [
      ("a", "selectAll"),
      ("c", "copy"),
      ("v", "paste"),
      ("x", "cut"),
      ("z", "undo"),
      ("Z", "redo"),
    ] {
      let modifiers: NSEvent.ModifierFlags = key == "Z" ? [.command, .shift] : .command

      #expect(panel.performKeyEquivalent(with: keyEvent(key, modifiers: modifiers)))
      #expect(textView.actions.last == expectedAction)
    }
  }

  @MainActor
  @Test(
    "The panel does not consume text-editing shortcuts outside a text editor"
  )
  func testNoEditingResponder() {
    let panel = makePanel()
    defer { panel.close() }
    panel.contentView?.addSubview(NSButton())

    #expect(!panel.performKeyEquivalent(with: keyEvent("c", modifiers: .command)))
  }

  @MainActor
  private func makePanel() -> LauncherPanel {
    let panel = LauncherPanel(
      contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.contentView = NSView(frame: panel.contentView?.bounds ?? .zero)
    panel.makeKeyAndOrderFront(nil)

    return panel
  }

  @MainActor
  private func keyEvent(
    _ characters: String,
    keyCode: UInt16 = 0,
    modifiers: NSEvent.ModifierFlags = [],
    repeating: Bool = false
  ) -> NSEvent {
    NSEvent.keyEvent(
      with: .keyDown,
      location: .zero,
      modifierFlags: modifiers,
      timestamp: 0,
      windowNumber: 0,
      context: nil,
      characters: characters,
      charactersIgnoringModifiers: characters,
      isARepeat: repeating,
      keyCode: keyCode
    )!
  }
}

private final class RecordingTextView: NSTextView {
  var actions: [String] = []
  var marked = false
  override func hasMarkedText() -> Bool { marked }

  override func copy(_ sender: Any?) { actions.append("copy") }
  override func cut(_ sender: Any?) { actions.append("cut") }
  override func paste(_ sender: Any?) { actions.append("paste") }
  override func selectAll(_ sender: Any?) { actions.append("selectAll") }
  @objc func undo(_ sender: Any?) { actions.append("undo") }
  @objc func redo(_ sender: Any?) { actions.append("redo") }
}
