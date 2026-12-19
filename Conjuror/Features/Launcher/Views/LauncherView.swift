import SwiftUI

struct LauncherView: View {
  @ObservedObject var store: LauncherStore
  @ObservedObject var settingsStore: SettingsStore
  @ObservedObject var hotKeyStore: HotKeyStore
  let onHide: () -> Void
  let onHeightChange: (CGFloat) -> Void

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: LauncherLayout.cornerRadius, style: .circular)
    VStack(spacing: 0) {
      LauncherSearchField(
        query: Binding(
          get: { store.query },
          set: { value in store.updateQuery(value) }
        ),
        mode: store.mode,
        onOpenSelected: store.openSelectedResult,
        onCycleMode: { store.cycleMode() },
        focusRequest: store.focusRequest
      )
      .padding(.horizontal, LauncherLayout.contentHorizontalPadding)
      .padding(.top, LauncherLayout.searchTopPadding)
      .padding(.bottom, LauncherLayout.searchBottomPadding)

      if isExpanded {
        Divider()
          .padding(.horizontal, usesSplitDetail ? 0 : LauncherLayout.contentHorizontalPadding)

        if let hotKeyErrorMessage = hotKeyStore.registrationErrorMessage {
          statusMessage(
            hotKeyErrorMessage,
            systemImage: "keyboard.badge.exclamationmark",
            color: .orange
          )
        }

        LauncherResultsView(store: store)

        if let pendingConfirmation = store.pendingConfirmation {
          confirmationBar(pendingConfirmation)
        } else if let actionErrorMessage = store.actionErrorMessage {
          actionError(actionErrorMessage)
        }
      }
    }
    .frame(
      width: LauncherLayout.width,
      height: contentHeight,
      alignment: .top
    )
    .glassEffect(.regular, in: shape)
    .clipShape(shape)
    .padding(LauncherLayout.windowMargin)
    .onChange(of: contentHeight) {
      onHeightChange(contentHeight)
    }
    .onExitCommand {
      if store.mode == .chat {
        if store.chat.generation != nil {
          store.chat.stop()
        } else {
          onHide()
        }
      } else if store.armedCommand != nil {
        store.cancelConfirmation()
      } else if store.pendingConfirmation != nil {
        store.cancelPendingAction()
      } else if !store.query.isEmpty {
        store.updateQuery("")
      } else {
        onHide()
      }
    }
  }

  private var isExpanded: Bool {
    store.mode != .applications || !store.query.isEmpty
  }

  private var catalogErrorMessage: String? {
    switch store.mode {
    case .applications:
      store.catalogErrorMessage
    case .chat, .clipboard, .emoji, .running, .systemCommands:
      nil
    case .files:
      store.fileSearchErrorMessage
    case .shortcuts:
      store.shortcutCatalogErrorMessage
    }
  }

  private var usesSplitDetail: Bool {
    guard isExpanded, catalogErrorMessage == nil else { return false }
    switch store.mode {
    case .clipboard:
      return !store.filteredClipboardItems.isEmpty
    case .files:
      return !store.fileResults.isEmpty
    default:
      return false
    }
  }

  private var contentHeight: CGFloat {
    guard isExpanded else {
      return LauncherLayout.collapsedHeight
    }

    if store.mode == .chat {
      return LauncherLayout.searchHeight + 300
        + (hotKeyStore.registrationErrorMessage == nil ? 0 : LauncherLayout.statusHeight)
    }

    if store.mode == .emoji {
      return LauncherLayout.emojiExpandedHeight(
        itemCount: store.resultCount,
        hasRecentHeader: store.query.isEmpty && !store.recentEmoji.isEmpty,
        hasHotKeyError: hotKeyStore.registrationErrorMessage != nil,
        maximumVisibleResults: settingsStore.maximumVisibleResults
      )
    }

    let extraResultsHeight: CGFloat =
      store.mode == .applications && store.calculatorResult != nil
      ? LauncherLayout.calculatorCardHeight - LauncherLayout.resultRowHeight
      : 0

    return LauncherLayout.expandedHeight(
      resultCount: store.resultCount,
      extraResultsHeight: extraResultsHeight,
      usesSplitDetail: usesSplitDetail,
      hasCatalogError: catalogErrorMessage != nil,
      hasHotKeyError: hotKeyStore.registrationErrorMessage != nil,
      hasLaunchError: store.actionErrorMessage != nil || store.pendingConfirmation != nil,
      maximumVisibleResults: settingsStore.maximumVisibleResults
    )
  }

  private func actionError(_ message: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: "exclamationmark.circle")
        .foregroundStyle(.red)

      Text(message)
        .lineLimit(1)

      Spacer()

      Button {
        store.clearActionError()
      } label: {
        Image(systemName: "xmark")
      }
      .buttonStyle(.plain)
      .help("Dismiss error")
    }
    .font(.caption)
    .padding(.horizontal, 12)
    .frame(height: LauncherLayout.statusHeight)
    .background(.red.opacity(0.06))
  }

  private func confirmationBar(_ confirmation: RunningApplicationConfirmation) -> some View {
    HStack(spacing: 6) {
      Image(systemName: "exclamationmark.triangle")
        .foregroundStyle(.red)

      Text(confirmation.message)
        .lineLimit(1)
        .truncationMode(.tail)

      Spacer()

      Button("Cancel", action: store.cancelPendingAction)
        .help("Cancel (Esc)")

      Button(confirmation.confirmTitle, role: .destructive, action: store.confirmPendingAction)
        .help("\(confirmation.confirmTitle) (Return)")
    }
    .font(.caption)
    .controlSize(.small)
    .padding(.horizontal, 12)
    .frame(height: LauncherLayout.statusHeight)
    .background(.red.opacity(0.06))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(confirmation.message)
  }

  private func statusMessage(
    _ message: String,
    systemImage: String,
    color: Color
  ) -> some View {
    HStack(spacing: 6) {
      Image(systemName: systemImage)
        .foregroundStyle(color)

      Text(message)
        .lineLimit(1)

      Spacer()
    }
    .font(.caption)
    .padding(.horizontal, 12)
    .frame(height: LauncherLayout.statusHeight)
    .background(color.opacity(0.06))
  }
}
