import SwiftUI

struct GeneralSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var launchAtLoginStore: LaunchAtLoginStore

  var body: some View {
    SettingsPane {
      SettingsGroup(title: "Startup") {
        SettingsRow(
          title: "Launch at login",
          description: "Start Conjuror automatically when you log in."
        ) {
          Toggle(
            "Launch at login",
            isOn: Binding(
              get: { launchAtLoginStore.isEnabled },
              set: { launchAtLoginStore.setEnabled($0) }
            )
          )
          .labelsHidden()
        } footer: {
          if launchAtLoginStore.status == .requiresApproval {
            HStack {
              SettingsNote(
                text: "Allow Conjuror in System Settings to finish enabling launch at login.",
                style: .warning
              )

              Spacer()
              Button("Open Login Items Settings") {
                launchAtLoginStore.openLoginItemsSettings()
              }
            }
          }

          if let errorMessage = launchAtLoginStore.errorMessage {
            SettingsNote(text: errorMessage, style: .error)
          }
        }
      }

      SettingsGroup(title: "Appearance") {
        SettingsRow(
          title: "Launcher appearance",
          description: "Choose the spacing and detail shown in the launcher."
        ) {
          Picker(
            "Launcher appearance",
            selection: Binding(
              get: { store.launcherAppearance },
              set: { store.setLauncherAppearance($0) }
            )
          ) {
            ForEach(LauncherAppearance.allCases) { appearance in
              Text(appearance.displayName).tag(appearance)
            }
          }
          .labelsHidden()
          .fixedSize()
        }

        SettingsRow(
          title: "Visible results",
          description: "Maximum results shown before scrolling."
        ) {
          HStack {
            Text("\(store.maximumVisibleResults)")
              .monospacedDigit()
              .frame(minWidth: 18)

            Stepper(
              "Visible results",
              value: Binding(
                get: { store.maximumVisibleResults },
                set: { value in
                  store.setMaximumVisibleResults(value)
                }
              ),
              in: SettingsStore.maximumVisibleResultsRange
            )
            .labelsHidden()
          }
        }
      }
    }
  }
}
