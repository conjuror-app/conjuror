import Foundation

@testable import Conjuror

func application(_ name: String, id: String? = nil, path: String? = nil) -> InstalledApplication {
  InstalledApplication(
    displayName: name,
    bundleIdentifier: id,
    url: URL(fileURLWithPath: path ?? "/Applications/\(name).app")
  )
}

@MainActor
func setMode(_ mode: LauncherMode, enabled: Bool, in settings: SettingsStore) {
  switch mode {
  case .chat: settings.setChatModeEnabled(enabled)
  case .clipboard: settings.setClipboardHistoryEnabled(enabled)
  case .emoji: settings.setEmojiModeEnabled(enabled)
  case .files: settings.setFilesModuleEnabled(enabled)
  case .shortcuts: settings.setShortcutsModeEnabled(enabled)
  case .running: settings.setRunningModeEnabled(enabled)
  case .systemCommands: settings.setSystemCommandsModeEnabled(enabled)
  case .applications: break
  }
}
