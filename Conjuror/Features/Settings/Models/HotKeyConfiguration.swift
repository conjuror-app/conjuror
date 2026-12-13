import Carbon.HIToolbox

struct HotKeyConfiguration: Codable, Equatable {
  static let defaultValue = HotKeyConfiguration(
    keyCode: UInt32(kVK_Space),
    modifiers: UInt32(optionKey),
    displayName: "⌥ Space"
  )

  /// Tapping fn (Globe) on its own. Carbon hotkeys can't register a lone modifier, so this is
  /// handled by `FunctionKeyMonitor` instead of `GlobalHotKey`.
  static let functionKey = HotKeyConfiguration(
    keyCode: UInt32(kVK_Function),
    modifiers: 0,
    displayName: "🌐 fn"
  )

  let keyCode: UInt32
  let modifiers: UInt32
  let displayName: String

  var isFunctionKey: Bool {
    keyCode == UInt32(kVK_Function) && modifiers == 0
  }
}

enum HotKeyAction: CaseIterable, Hashable {
  case launcher
  case shortcuts
  case emoji
  case files
  case clipboard
  case running
  case systemCommands

  var launcherMode: LauncherMode? {
    switch self {
    case .launcher: nil
    case .shortcuts: .shortcuts
    case .emoji: .emoji
    case .files: .files
    case .clipboard: .clipboard
    case .running: .running
    case .systemCommands: .systemCommands
    }
  }

  /// The shortcut assigned before the user has changed it. Modes added after the first release
  /// start without one, so an update doesn't take over keys that other apps may already use.
  var initialConfiguration: HotKeyConfiguration? {
    switch self {
    case .running, .systemCommands: nil
    case .launcher, .shortcuts, .emoji, .files, .clipboard: defaultConfiguration
    }
  }

  var defaultConfiguration: HotKeyConfiguration {
    switch self {
    case .launcher: .defaultValue
    case .shortcuts:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_Space),
        modifiers: UInt32(optionKey | shiftKey),
        displayName: "⌥⇧ Space"
      )
    case .emoji:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_E),
        modifiers: UInt32(optionKey | shiftKey),
        displayName: "⌥⇧ E"
      )
    case .files:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_F),
        modifiers: UInt32(cmdKey | shiftKey),
        displayName: "⌘⇧ F"
      )
    case .clipboard:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_V),
        modifiers: UInt32(optionKey | shiftKey),
        displayName: "⌥⇧ V"
      )
    case .running:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_R),
        modifiers: UInt32(optionKey | shiftKey),
        displayName: "⌥⇧ R"
      )
    case .systemCommands:
      HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_S),
        modifiers: UInt32(optionKey | shiftKey),
        displayName: "⌥⇧ S"
      )
    }
  }
}

enum HotKeyTarget: Hashable {
  case action(HotKeyAction)
  case application(path: String)
}
