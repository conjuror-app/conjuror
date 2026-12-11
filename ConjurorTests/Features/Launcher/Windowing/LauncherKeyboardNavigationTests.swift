import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import Conjuror

@Suite("Launcher Keyboard Navigation")
struct LauncherKeyboardNavigationTests {
  @Test("Command shortcuts ignore Caps Lock and reject other modifiers")
  func testCommandModifiers() {
    #expect(LauncherKeyboardNavigation.relevantModifiers([.command, .capsLock]) == .command)
    #expect(LauncherKeyboardNavigation.relevantModifiers([.command, .option]) != .command)
  }

  @Test("Tab cycles forward and Shift-Tab cycles backward")
  func testModeCycleDirection() {
    let tab = UInt16(kVK_Tab)
    #expect(LauncherKeyboardNavigation.modeCycleDirection(keyCode: tab, modifiers: []) == .forward)
    #expect(
      LauncherKeyboardNavigation.modeCycleDirection(keyCode: tab, modifiers: .shift) == .backward
    )
    #expect(
      LauncherKeyboardNavigation.modeCycleDirection(
        keyCode: tab,
        modifiers: [.shift, .capsLock]
      ) == .backward
    )
    #expect(LauncherKeyboardNavigation.modeCycleDirection(keyCode: tab, modifiers: .control) == nil)
    #expect(LauncherKeyboardNavigation.modeCycleDirection(keyCode: tab, modifiers: .command) == nil)
  }

  @Test("Held Return or Enter repeats are ignored, but a new press is not")
  func testRepeatedSubmit() {
    #expect(
      LauncherKeyboardNavigation.isRepeatedSubmit(keyCode: UInt16(kVK_Return), isARepeat: true)
    )
    #expect(
      LauncherKeyboardNavigation.isRepeatedSubmit(
        keyCode: UInt16(kVK_ANSI_KeypadEnter),
        isARepeat: true
      )
    )
    #expect(
      !LauncherKeyboardNavigation.isRepeatedSubmit(keyCode: UInt16(kVK_Return), isARepeat: false)
    )
    #expect(
      !LauncherKeyboardNavigation.isRepeatedSubmit(keyCode: UInt16(kVK_DownArrow), isARepeat: true)
    )
  }

  @Test("Horizontal navigation requires opt-in")
  func testHorizontalNavigationRequiresOptIn() {
    #expect(
      (LauncherKeyboardNavigation.direction(
        forKeyCode: UInt16(kVK_LeftArrow),
        modifiers: [],
        hasMarkedText: false
      )) == nil
    )
    #expect(
      LauncherKeyboardNavigation.direction(
        forKeyCode: UInt16(kVK_RightArrow),
        modifiers: [],
        hasMarkedText: false,
        allowsHorizontalNavigation: true
      ) == .right
    )
  }

  @Test("Keyboard navigation ignores modified arrows and marked text")
  func testArrowModifiersAndMarkedText() {
    #expect(
      (LauncherKeyboardNavigation.direction(
        forKeyCode: UInt16(kVK_UpArrow),
        modifiers: .option,
        hasMarkedText: false
      )) == nil
    )
    #expect(
      (LauncherKeyboardNavigation.direction(
        forKeyCode: UInt16(kVK_DownArrow),
        modifiers: [],
        hasMarkedText: true
      )) == nil
    )
    #expect(
      (LauncherKeyboardNavigation.direction(
        forKeyCode: UInt16(kVK_DownArrow),
        modifiers: .numericPad,
        hasMarkedText: false
      )) != nil
    )
  }

  @Test("Text-editing commands ignore unsupported modifiers and keys")
  func testUnsupportedEditingShortcuts() {
    #expect(command("a", modifiers: .option) == nil)
    #expect(command("b") == nil)
    #expect(command(nil) == nil)
  }

  private func command(
    _ characters: String?,
    modifiers: NSEvent.ModifierFlags = .command
  ) -> LauncherTextEditingCommand? {
    LauncherTextEditingCommand.command(
      charactersIgnoringModifiers: characters,
      modifiers: modifiers
    )
  }
}
