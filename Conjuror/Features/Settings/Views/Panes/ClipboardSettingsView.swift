import AppKit
import SwiftUI

struct ClipboardSettingsView: View {
  @ObservedObject var store: SettingsStore
  @ObservedObject var launcherStore: LauncherStore
  @ObservedObject var hotKeyStore: HotKeyStore

  var body: some View {
    ModeSettingsPane(
      store: store,
      hotKeyStore: hotKeyStore,
      section: .clipboard,
      title: "Clipboard history",
      status: store.isClipboardHistoryEnabled
        ? store.isClipboardRecordingPaused
          ? "Paused. Saved items stay searchable until you resume recording."
          : "Keeping text, images, and files you copy so you can search and paste them again."
        : "Off. Turn on to search and paste items you copied.",
      isOn: Binding(
        get: { store.isClipboardHistoryEnabled },
        set: { store.setClipboardHistoryEnabled($0) }
      ),
      action: .clipboard,
      shortcutDescription: "Open the launcher directly in clipboard history.",
      footer: {
        SettingsNote(
          text:
            "History stays on this Mac. Conjuror skips text from password managers and anything an app marks as secret. Turning history off deletes it."
        )

        if store.isClipboardHistoryEnabled, isPasteboardDenied {
          SettingsNote(
            text:
              "macOS is blocking Conjuror from reading the clipboard. Allow pasteboard access for Conjuror in System Settings → Privacy & Security.",
            style: .warning
          )
        }
      },
      rows: {
        SettingsRow(
          title: "Paste into apps",
          description: canPaste
            ? "Return pastes the selected item into the app you were using."
            : "Allow Accessibility access so Return can paste. Until then, Return only copies."
        ) {
          HStack(spacing: 10) {
            PermissionStatusLabel(status: canPaste ? .allowed : .notAllowed)

            if !canPaste {
              Button("Grant Access") {
                KeystrokeClipboardPaster.requestAccess()
              }
            }
          }
        }
      },
      groups: {
        SettingsGroup(title: "History") {
          SettingsRow(
            title: "Keep history for",
            description: "Older items are removed. Up to 1,000 items are kept."
          ) {
            Picker(
              "Keep history for",
              selection: Binding(
                get: { store.clipboardHistoryRetention },
                set: { store.setClipboardHistoryRetention($0) }
              )
            ) {
              ForEach(ClipboardHistoryRetention.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
          }

          SettingsRow(
            title: "Clear history",
            description: "Delete every item in your clipboard history."
          ) {
            Button("Clear History…") { isConfirmingClear = true }
              .buttonStyle(SettingsDestructiveButtonStyle())
          }
          .confirmationDialog(
            "Clear clipboard history?",
            isPresented: $isConfirmingClear
          ) {
            Button(
              "Clear History",
              role: .destructive,
              action: launcherStore.clearClipboardHistory
            )
          } message: {
            Text("This deletes every item in your clipboard history.")
          }
        }
      }
    )
    .onAppear(perform: refreshAccess)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      refreshAccess()
    }
  }

  @State private var canPaste = false
  @State private var isPasteboardDenied = false
  @State private var isConfirmingClear = false

  private func refreshAccess() {
    canPaste = launcherStore.pastesIntoPreviousApp
    isPasteboardDenied = NSPasteboard.general.accessBehavior == .alwaysDeny
  }
}
