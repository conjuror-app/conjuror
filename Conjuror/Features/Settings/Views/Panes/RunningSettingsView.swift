import SwiftUI

struct RunningSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var hotKeyStore: HotKeyStore

  var body: some View {
    SettingsPane {
      SettingsHeroCard(
        section: .running,
        title: "Running Apps",
        status: store.isRunningModeEnabled
          ? "Switching to, hiding, and quitting running apps. Excluded apps are hidden."
          : "Off. Turn on to switch between and quit running apps from the launcher.",
        isOn: Binding(
          get: { store.isRunningModeEnabled },
          set: { isEnabled in
            store.setRunningModeEnabled(isEnabled)
            hotKeyStore.register()
          }
        )
      )

      if store.isRunningModeEnabled {
        SettingsGroup(title: "Launcher") {
          ModeShortcutSettingsRow(
            description: "Open the launcher directly in running apps mode.",
            action: .running,
            store: store,
            hotKeyStore: hotKeyStore
          )
        }
      }
    }
  }
}
