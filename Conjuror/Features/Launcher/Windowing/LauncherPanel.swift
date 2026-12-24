import AppKit
import SwiftUI

final class LauncherPanel: NSPanel {
  var onMoveSelection: ((MoveCommandDirection) -> Void)?
  var onCycleMode: ((LauncherKeyboardNavigation.ModeCycleDirection) -> Void)?
  var onRevealSelection: (() -> Void)?
  var onOpenWebSearch: (() -> Void)?
  var allowsHorizontalNavigation: (() -> Bool)?
  var handlesRunningApplicationCommands: (() -> Bool)?
  var onRunningApplicationCommand: ((RunningApplicationCommand) -> Void)?
  var handlesClipboardCommands: (() -> Bool)?
  var onDeleteClipboardItem: (() -> Void)?
  var onPinClipboardItem: (() -> Void)?
  var onCycleClipboardFilter: (() -> Void)?
  var onPasteClipboardPlainText: (() -> Void)?
  var handlesEmojiCommands: (() -> Bool)?
  var onCycleEmojiSkinTone: (() -> Void)?
  var onOpenSettings: (() -> Void)?
  var onTerminate: (() -> Void) = { NSApp.terminate(nil) }

  override var canBecomeKey: Bool { true }

  override func sendEvent(_ event: NSEvent) {
    guard event.type == .keyDown else { return super.sendEvent(event) }

    let keyCode = event.keyCode
    let modifiers = event.modifierFlags

    if LauncherKeyboardNavigation.isRepeatedSubmit(keyCode: keyCode, isARepeat: event.isARepeat) {
      return
    } else if let direction = LauncherKeyboardNavigation.modeCycleDirection(
      keyCode: keyCode,
      modifiers: modifiers
    ) {
      onCycleMode?(direction)
    } else if LauncherKeyboardNavigation.revealsSelection(keyCode: keyCode, modifiers: modifiers) {
      onRevealSelection?()
    } else if LauncherKeyboardNavigation.opensWebSearch(keyCode: keyCode, modifiers: modifiers) {
      onOpenWebSearch?()
    } else if handlesClipboardCommands?() == true,
      LauncherKeyboardNavigation.pastesAsPlainText(keyCode: keyCode, modifiers: modifiers)
    {
      onPasteClipboardPlainText?()
    } else if handlesEmojiCommands?() == true,
      LauncherKeyboardNavigation.cyclesEmojiSkinTone(
        charactersIgnoringModifiers: event.charactersIgnoringModifiers,
        modifiers: modifiers
      )
    {
      onCycleEmojiSkinTone?()
    } else if let direction = LauncherKeyboardNavigation.direction(
      forKeyCode: keyCode,
      modifiers: modifiers,
      hasMarkedText: (firstResponder as? NSTextView)?.hasMarkedText() == true,
      allowsHorizontalNavigation: allowsHorizontalNavigation?() == true
    ) {
      onMoveSelection?(direction)
    } else {
      super.sendEvent(event)
    }
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = LauncherKeyboardNavigation.relevantModifiers(event.modifierFlags)

    if handlesRunningApplicationCommands?() == true,
      let command = LauncherKeyboardNavigation.runningApplicationCommand(
        keyCode: event.keyCode,
        charactersIgnoringModifiers: event.charactersIgnoringModifiers,
        modifiers: modifiers
      )
    {
      onRunningApplicationCommand?(command)

      return true
    }

    if handlesClipboardCommands?() == true {
      if LauncherKeyboardNavigation.deletesClipboardItem(
        keyCode: event.keyCode,
        charactersIgnoringModifiers: event.charactersIgnoringModifiers,
        modifiers: modifiers
      ) {
        onDeleteClipboardItem?()

        return true
      }

      if LauncherKeyboardNavigation.togglesClipboardPin(
        charactersIgnoringModifiers: event.charactersIgnoringModifiers,
        modifiers: modifiers
      ) {
        onPinClipboardItem?()

        return true
      }

      if LauncherKeyboardNavigation.cyclesClipboardFilter(
        charactersIgnoringModifiers: event.charactersIgnoringModifiers,
        modifiers: modifiers
      ) {
        onCycleClipboardFilter?()

        return true
      }
    }

    if modifiers == .command {
      switch event.charactersIgnoringModifiers?.lowercased() {
      case ",":
        onOpenSettings?()

        return true
      case "q":
        onTerminate()

        return true
      default:
        break
      }
    }

    if let command = LauncherTextEditingCommand.command(
      charactersIgnoringModifiers: event.charactersIgnoringModifiers,
      modifiers: modifiers
    ), let textView = firstResponder as? NSTextView {
      let target = textView.responds(to: command.action) ? textView : nil
      return NSApp.sendAction(command.action, to: target, from: self)
    }

    return super.performKeyEquivalent(with: event)
  }
}
