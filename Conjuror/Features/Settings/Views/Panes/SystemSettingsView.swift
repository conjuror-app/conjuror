import SwiftUI

struct SystemSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var hotKeyStore: HotKeyStore

  var body: some View {
    SettingsPane {
      SettingsHeroCard(
        section: .system,
        title: "System Commands",
        status: store.isSystemCommandsModeEnabled
          ? "Lock, sleep, restart, and other system commands have their own mode."
          : "Off. Turn on to search system commands in their own mode.",
        isOn: Binding(
          get: { store.isSystemCommandsModeEnabled },
          set: { isEnabled in
            store.setSystemCommandsModeEnabled(isEnabled)
            hotKeyStore.register()
          }
        )
      )

      if store.isSystemCommandsModeEnabled {
        SettingsGroup(title: "Launcher") {
          ModeShortcutSettingsRow(
            description: "Open the launcher directly in system commands mode.",
            action: .systemCommands,
            store: store,
            hotKeyStore: hotKeyStore
          )
        }
      }
    }
  }
}
