import SwiftUI

struct FilesSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var hotKeyStore: HotKeyStore

  var body: some View {
    ModeSettingsPane(
      store: store,
      hotKeyStore: hotKeyStore,
      section: .files,
      title: "Files",
      status: store.isFilesModuleEnabled
        ? "Searching Spotlight-indexed files and folders."
        : "Off. Turn on to search files and folders from the launcher.",
      isOn: Binding(get: { store.isFilesModuleEnabled }, set: { store.setFilesModuleEnabled($0) }),
      action: .files,
      shortcutDescription: "Open the launcher directly in files mode.",
      footer: { EmptyView() },
      rows: { EmptyView() },
      groups: {
        SettingsGroup(title: "Folder access") {
          SettingsRow(
            title: "Protected folders",
            description:
              "Allow Conjuror to find files in Desktop, Documents, Downloads, and iCloud Drive."
          ) {
            Button("Grant Access") {
              FileAccessAuthorizer.requestAccess()
            }
          } footer: {
            SettingsNote(
              text:
                "macOS controls access to protected folders. Approve each prompt to include that folder in file search results."
            )
          }
        }
      }
    )
  }
}
