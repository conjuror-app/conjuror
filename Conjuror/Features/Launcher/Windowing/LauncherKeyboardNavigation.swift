import AppKit
import Carbon.HIToolbox
import SwiftUI

enum LauncherKeyboardNavigation {
  private static let conflictingModifiers: NSEvent.ModifierFlags = [
    .command,
    .control,
    .option,
    .shift,
  ]

  static func relevantModifiers(_ modifiers: NSEvent.ModifierFlags) -> NSEvent.ModifierFlags {
    modifiers.intersection(conflictingModifiers)
  }

  enum ModeCycleDirection: Equatable {
    case forward
    case backward
  }

  static func modeCycleDirection(
    keyCode: UInt16,
    modifiers: NSEvent.ModifierFlags
  ) -> ModeCycleDirection? {
    guard Int(keyCode) == kVK_Tab else { return nil }

    switch relevantModifiers(modifiers) {
    case []: return .forward
    case .shift: return .backward
    default: return nil
    }
  }

  static func revealsSelection(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
    [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(keyCode))
      && relevantModifiers(modifiers) == .command
  }

  static func isRepeatedSubmit(keyCode: UInt16, isARepeat: Bool) -> Bool {
    isARepeat && [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(keyCode))
  }

  static func opensWebSearch(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
    [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(keyCode))
      && relevantModifiers(modifiers) == .option
  }

  static func pastesAsPlainText(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
    [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(keyCode))
      && relevantModifiers(modifiers) == .shift
  }

  static func togglesClipboardPin(
    charactersIgnoringModifiers: String?,
    modifiers: NSEvent.ModifierFlags
  ) -> Bool {
    relevantModifiers(modifiers) == .command && charactersIgnoringModifiers == "."
  }

  static func cyclesClipboardFilter(
    charactersIgnoringModifiers: String?,
    modifiers: NSEvent.ModifierFlags
  ) -> Bool {
    relevantModifiers(modifiers) == .command && charactersIgnoringModifiers?.lowercased() == "p"
  }

  static func cyclesEmojiSkinTone(
    charactersIgnoringModifiers: String?,
    modifiers: NSEvent.ModifierFlags
  ) -> Bool {
    relevantModifiers(modifiers) == .option && charactersIgnoringModifiers?.lowercased() == "t"
  }

  static func runningApplicationCommand(
    keyCode: UInt16,
    charactersIgnoringModifiers: String?,
    modifiers: NSEvent.ModifierFlags
  ) -> RunningApplicationCommand? {
    let modifiers = relevantModifiers(modifiers)

    if Int(keyCode) == kVK_Delete {
      switch modifiers {
      case .command: return .quit
      case [.command, .option]: return .forceQuit
      case [.command, .shift]: return .quitAll
      default: return nil
      }
    }

    switch (modifiers, charactersIgnoringModifiers?.lowercased()) {
    case (.command, "h"): return .hide
    case ([.command, .option], "h"): return .hideOthers
    case (.command, "r"): return .relaunch
    default: return nil
    }
  }

  static func deletesClipboardItem(
    keyCode: UInt16 = 0,
    charactersIgnoringModifiers: String?,
    modifiers: NSEvent.ModifierFlags
  ) -> Bool {
    let relevant = relevantModifiers(modifiers)
    if relevant == .control, charactersIgnoringModifiers?.lowercased() == "x" {
      return true
    }

    return relevant == .command && Int(keyCode) == kVK_Delete
  }

  static func direction(
    forKeyCode keyCode: UInt16,
    modifiers: NSEvent.ModifierFlags,
    hasMarkedText: Bool,
    allowsHorizontalNavigation: Bool = false
  ) -> MoveCommandDirection? {
    guard !hasMarkedText,
      relevantModifiers(modifiers).isEmpty
    else {
      return nil
    }

    switch Int(keyCode) {
    case kVK_UpArrow:
      return .up
    case kVK_DownArrow:
      return .down
    case kVK_LeftArrow where allowsHorizontalNavigation:
      return .left
    case kVK_RightArrow where allowsHorizontalNavigation:
      return .right
    default:
      return nil
    }
  }
}
