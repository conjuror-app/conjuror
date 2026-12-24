import SwiftUI

struct AppsSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var launcherStore: LauncherStore
  @ObservedObject var hotKeyStore: HotKeyStore

  var body: some View {
    SettingsPane(scrolls: false) {
      SettingsGroup(title: "Launcher") {
        SettingsRow(
          title: "Keyboard shortcut",
          description: "Show or hide the apps launcher from anywhere."
        ) {
          ShortcutRecorder(
            configuration: store.hotKeyConfiguration,
            onChange: { configuration in
              hotKeyErrorMessage = hotKeyStore.updateConfiguration(configuration, for: .launcher)
              return hotKeyErrorMessage == nil
            },
            onRecordingChange: hotKeyStore.setShortcutRecording
          )
          .frame(width: 120, height: 28)
        } footer: {
          if let hotKeyErrorMessage {
            SettingsNote(text: hotKeyErrorMessage, style: .error)
          }
        }
      }

      Picker("Apps settings", selection: $tab) {
        ForEach(AppsTab.allCases) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .frame(maxWidth: .infinity)

      Group {
        switch tab {
        case .results:
          ScrollView {
            VStack(alignment: .leading, spacing: 8) {
              SettingsGroup {
                toggleRow(
                  "System Settings",
                  description: "Sections of System Settings, such as Wi-Fi or Displays.",
                  isOn: Binding(
                    get: { store.showsSystemSettingsItems },
                    set: { store.setShowsSystemSettingsItems($0) }
                  )
                )
                toggleRow(
                  "System commands",
                  description: "Lock, sleep, restart, and other commands. System mode is separate.",
                  isOn: Binding(
                    get: { store.showsSystemCommands },
                    set: { store.setShowsSystemCommands($0) }
                  )
                )
                toggleRow(
                  "Calculator",
                  description: "Answers to maths, unit, date, time zone, and currency queries.",
                  isOn: Binding(
                    get: { store.showsCalculatorResults },
                    set: { store.setShowsCalculatorResults($0) }
                  )
                )
                toggleRow(
                  "Quicklink keywords",
                  description: "Open a quicklink by its keyword, such as “gh swift testing”.",
                  isOn: Binding(
                    get: { store.showsQuicklinkKeywordMatches },
                    set: { store.setShowsQuicklinkKeywordMatches($0) }
                  )
                )
                toggleRow(
                  "Quicklink suggestions",
                  description: "Quicklinks whose names match your search.",
                  isOn: Binding(
                    get: { store.showsQuicklinkNameMatches },
                    set: { store.setShowsQuicklinkNameMatches($0) }
                  )
                )
                toggleRow(
                  "Move cursor to activated app",
                  description: "Warp the pointer to the center of the app window you open.",
                  isOn: Binding(
                    get: { store.followsActivatedApplicationCursor },
                    set: { store.setFollowsActivatedApplicationCursor($0) }
                  )
                )
              }

              SettingsNote(text: "Choose the web search fallback in Quicklinks settings.")
                .padding(.leading, SettingsCardMetrics.horizontalPadding)
            }
          }
        case .customizations:
          ApplicationCustomizationsView(
            store: store,
            launcherStore: launcherStore,
            hotKeyStore: hotKeyStore
          )
        case .excluded:
          ExcludedApplicationsView(store: store, launcherStore: launcherStore)
        }
      }
      .frame(maxHeight: .infinity)

      HStack {
        Spacer()
        Button("Reset to Defaults") {
          store.resetToDefaults()
          hotKeyStore.register()
          hotKeyErrorMessage = hotKeyStore.registrationErrorMessage
        }
        .buttonStyle(SettingsDestructiveButtonStyle())
      }
    }
  }

  @State private var hotKeyErrorMessage: String?
  @State private var tab = AppsTab.results

  private func toggleRow(
    _ title: String,
    description: String,
    isOn: Binding<Bool>
  ) -> some View {
    SettingsRow(title: title, description: description) {
      Toggle(title, isOn: isOn)
        .labelsHidden()
    }
  }
}

private enum AppsTab: CaseIterable, Identifiable {
  case results
  case customizations
  case excluded

  var id: Self { self }

  var title: String {
    switch self {
    case .results: "Results"
    case .customizations: "Aliases & Hotkeys"
    case .excluded: "Excluded"
    }
  }
}
