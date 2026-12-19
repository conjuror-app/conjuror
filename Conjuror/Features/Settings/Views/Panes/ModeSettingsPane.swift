import SwiftUI

struct ModeSettingsPane<Footer: View, Rows: View, Groups: View>: View {
  let store: SettingsStore
  let hotKeyStore: HotKeyStore
  let section: SettingsSection
  let title: String
  let status: String
  let isOn: Binding<Bool>
  let action: HotKeyAction
  let shortcutDescription: String
  @ViewBuilder var footer: () -> Footer
  @ViewBuilder var rows: () -> Rows
  @ViewBuilder var groups: () -> Groups

  var body: some View {
    SettingsPane {
      SettingsHeroCard(section: section, title: title, status: status, isOn: isOn, footer: footer)
      if isOn.wrappedValue {
        SettingsGroup(title: "Launcher") {
          ModeShortcutSettingsRow(
            description: shortcutDescription,
            action: action,
            store: store,
            hotKeyStore: hotKeyStore
          )
          rows()
        }
        groups()
      }
    }
  }
}
