import AppKit
import SwiftUI

struct LauncherResultsView: View {
  @ObservedObject var store: LauncherStore

  @ViewBuilder
  var body: some View {
    switch store.mode {
    case .applications:
      applicationResults
    case .chat:
      ChatView(chat: store.chat, newChat: store.newChat, copyReply: store.revealSelectedResult)
    case .clipboard:
      clipboardResults
    case .emoji:
      emojiResults
    case .files:
      fileResults
    case .running:
      runningApplicationResults
    case .shortcuts:
      shortcutResults
    case .systemCommands:
      systemCommandResults
    }
  }

  @ViewBuilder
  private var applicationResults: some View {
    if store.calculatorResult != nil || store.quicklinkResultCount > 0 {
      applicationList
    } else if store.isLoading, store.applications.isEmpty {
      loadingState("Loading applications…")
    } else if let catalogErrorMessage = store.catalogErrorMessage {
      errorState(catalogErrorMessage, retry: store.loadApplications)
    } else if store.filteredResults.isEmpty {
      emptyState(
        systemImage: store.query.isEmpty ? "app.dashed" : "magnifyingglass",
        message: store.query.isEmpty ? "No applications found" : "No matches"
      )
    } else {
      applicationList
    }
  }

  private var applicationList: some View {
    resultsScrollView {
      if let match = store.keywordQuicklinkMatch {
        quicklinkRow(match, id: .quicklink(match.quicklink.id))
      }

      if let calculatorResult = store.calculatorResult {
        CalculatorResultRow(
          result: calculatorResult,
          isSelected: store.isCalculatorSelected,
          onHover: { store.selectOnHover(.calculator) },
          onCopy: store.copyCalculatorResult
        )
        .id(LauncherResultID.calculator)
      }

      ForEach(store.filteredResults) { result in
        switch result {
        case .application(let application):
          ApplicationResultRow(
            application: application,
            alias: store.alias(for: application),
            isRunning: store.isApplicationRunning(application),
            isSelected: store.selectedResultID == result.id,
            onHover: { store.selectOnHover(result.id) },
            onOpen: { store.open(application) }
          )
          .id(result.id)
        case .systemCommand(let command):
          systemCommandRow(command)
        }
      }

      ForEach(store.filteredQuicklinks) { quicklink in
        quicklinkRow(
          QuicklinkMatcher.Match(quicklink: quicklink, argument: ""),
          id: .quicklink(quicklink.id)
        )
      }

      if let match = store.webSearchMatch {
        quicklinkRow(match, id: .webSearch)
      }
    }
  }

  @ViewBuilder
  private var systemCommandResults: some View {
    if store.filteredSystemCommands.isEmpty {
      emptyState(systemImage: "magnifyingglass", message: "No matches")
    } else {
      resultsScrollView {
        ForEach(store.filteredSystemCommands) { command in
          systemCommandRow(command)
        }
      }
    }
  }

  @ViewBuilder
  private var clipboardResults: some View {
    VStack(spacing: 0) {
      if !store.isClipboardHistoryEmpty || store.clipboardFilterKind != .all {
        clipboardFilterBar
        Divider()
      }

      if store.filteredClipboardItems.isEmpty {
        emptyState(
          systemImage: store.isClipboardHistoryEmpty && store.isClipboardRecordingPaused
            ? "pause.circle"
            : store.query.isEmpty && store.clipboardFilterKind == .all
              ? "doc.on.clipboard" : "magnifyingglass",
          message: clipboardEmptyMessage
        )
      } else {
        splitResultsView {
          ForEach(store.filteredClipboardItems) { item in
            ClipboardResultRow(
              item: item,
              previewImageData: store.clipboardPreviewImageData(for: item),
              isSelected: store.selectedResultID == .clipboardItem(item.id),
              actionTitle: store.clipboardActionTitle,
              onHover: { store.selectOnHover(.clipboardItem(item.id)) },
              onSelect: { store.paste(item) }
            )
            .id(LauncherResultID.clipboardItem(item.id))
          }
        } detail: {
          if let item = store.selectedClipboardItem {
            ClipboardDetailPane(
              item: item,
              fullText: store.clipboardFullText(for: item),
              previewImageData: store.clipboardPreviewImageData(for: item),
              pastesIntoPreviousApp: store.pastesIntoPreviousApp,
              actionTitle: store.clipboardActionTitle,
              onTogglePin: store.togglePinSelectedClipboardItem,
              onCopyOCRText: store.copyOCRTextFromSelectedClipboardItem
            )
          }
        }
      }
    }
  }

  private var clipboardEmptyMessage: String {
    if store.isClipboardHistoryEmpty {
      return store.isClipboardRecordingPaused
        ? "Clipboard recording is paused"
        : "Copy text, an image, or a file to see it here"
    }

    return "No matches"
  }

  private var clipboardFilterBar: some View {
    HStack(spacing: 8) {
      let count = store.filteredClipboardItems.count
      Text(count == 1 ? "1 entry" : "\(count) entries")
        .font(.system(size: 11))
        .foregroundStyle(.secondary)

      if store.isClipboardRecordingPaused {
        Text("Paused")
          .font(.system(size: 10.5, weight: .medium))
          .foregroundStyle(.orange)
          .padding(.horizontal, 6)
          .padding(.vertical, 1.5)
          .background(.orange.opacity(0.12), in: Capsule())
      }

      Spacer()

      Menu {
        ForEach(ClipboardItemKind.allCases) { kind in
          Button {
            store.setClipboardFilter(kind)
          } label: {
            if kind == store.clipboardFilterKind {
              Label(kind.title, systemImage: "checkmark")
            } else {
              Text(kind.title)
            }
          }
        }
      } label: {
        HStack(spacing: 5) {
          Text(store.clipboardFilterKind.title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary.opacity(0.85))
          Text("⌘P")
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
          Image(systemName: "chevron.down")
            .font(.system(size: 8.5, weight: .semibold))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.primary.opacity(0.08), in: Capsule())
      }
      .buttonStyle(.plain)
      .menuIndicator(.hidden)
      .fixedSize()
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 5)
  }

  @ViewBuilder
  private var emojiResults: some View {
    if store.displayedEmoji.isEmpty {
      emptyState(systemImage: "magnifyingglass", message: "No matches")
    } else {
      VStack(spacing: 0) {
        resultsScrollView(horizontalPadding: 8) {
          if store.query.isEmpty, !store.recentEmoji.isEmpty {
            Text("Recently Used")
              .font(.caption)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading)
              .frame(height: LauncherLayout.emojiRecentHeaderHeight)
              .padding(.horizontal, 4)
          }
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.flexible(), spacing: LauncherLayout.emojiRowSpacing),
              count: LauncherLayout.emojiColumnCount
            ),
            spacing: LauncherLayout.emojiRowSpacing
          ) {
            ForEach(store.displayedEmoji) { emoji in
              EmojiResultCell(
                emoji: emoji,
                isSelected: store.selectedResultID == .emoji(emoji.id),
                onHover: { store.selectOnHover(.emoji(emoji.id)) },
                onChoose: { store.paste(emoji) }
              )
              .id(LauncherResultID.emoji(emoji.id))
            }
          }
        }

        if let selectedEmoji = store.selectedEmoji {
          emojiInlineBar(selectedEmoji)
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
      }
    }
  }

  @ViewBuilder
  private var fileResults: some View {
    if store.isSearchingFiles, store.fileResults.isEmpty {
      loadingState("Searching files…")
    } else if let errorMessage = store.fileSearchErrorMessage {
      errorState(errorMessage, retry: store.retryFileSearch)
    } else if store.fileResults.isEmpty {
      emptyState(
        systemImage: store.query.isEmpty ? "doc.text.magnifyingglass" : "magnifyingglass",
        message: fileEmptyStateMessage
      )
    } else {
      splitResultsView {
        ForEach(store.fileResults) { file in
          FileResultRow(
            result: file,
            isSelected: store.selectedResultID == .file(file.id),
            onHover: { store.selectOnHover(.file(file.id)) },
            onOpen: { store.open(file) }
          )
          .id(LauncherResultID.file(file.id))
        }
      } detail: {
        fileDetailPane(store.selectedFileResult)
      }
    }
  }

  private var fileEmptyStateMessage: String {
    let query = store.query.trimmingCharacters(in: .whitespacesAndNewlines)
    if query.isEmpty {
      return "Type to search files and folders"
    }
    if query.count < LauncherFileController.minimumQueryLength {
      return "Type at least 2 characters"
    }
    return "No matches"
  }

  @ViewBuilder
  private var runningApplicationResults: some View {
    if store.filteredRunningApplications.isEmpty {
      emptyState(
        systemImage: store.query.isEmpty ? "macwindow" : "magnifyingglass",
        message: store.query.isEmpty ? "No running apps" : "No matches"
      )
    } else {
      resultsScrollView {
        ForEach(store.filteredRunningApplications) { application in
          RunningApplicationResultRow(
            application: application,
            isSelected: store.selectedResultID == .runningApplication(application.id),
            onHover: { store.selectOnHover(.runningApplication(application.id)) },
            onSwitch: { store.switchTo(application) }
          )
          .id(LauncherResultID.runningApplication(application.id))
        }
      }
    }
  }

  @ViewBuilder
  private var shortcutResults: some View {
    if store.isLoadingShortcuts, store.shortcuts.isEmpty {
      loadingState("Loading shortcuts…")
    } else if let errorMessage = store.shortcutCatalogErrorMessage {
      errorState(errorMessage, retry: store.loadShortcuts)
    } else if store.filteredShortcuts.isEmpty {
      emptyState(
        systemImage: store.query.isEmpty ? "square.stack.3d.up" : "magnifyingglass",
        message: store.query.isEmpty ? "No shortcuts without input found" : "No matches"
      )
    } else {
      resultsScrollView {
        ForEach(store.filteredShortcuts) { shortcut in
          ShortcutResultRow(
            shortcut: shortcut,
            isSelected: store.selectedResultID == .shortcut(shortcut.id),
            onHover: { store.selectOnHover(.shortcut(shortcut.id)) },
            onRun: { store.run(shortcut) }
          )
          .id(LauncherResultID.shortcut(shortcut.id))
        }
      }
    }
  }

  private func systemCommandRow(_ command: SystemCommand) -> some View {
    let id = LauncherResultID.systemCommand(command.id)

    return SystemCommandResultRow(
      command: command,
      isSelected: store.selectedResultID == id,
      isArmed: store.armedCommand == command,
      onHover: { store.selectOnHover(id) },
      onRun: { store.run(command) }
    )
    .id(id)
  }

  private func quicklinkRow(_ match: QuicklinkMatcher.Match, id: LauncherResultID) -> some View {
    QuicklinkResultRow(
      match: match,
      isWebSearch: id == .webSearch,
      isSelected: store.selectedResultID == id,
      onHover: { store.selectOnHover(id) },
      onOpen: { store.open(match) }
    )
    .id(id)
  }

  private func splitResultsView<Rows: View, Detail: View>(
    @ViewBuilder rows: @escaping () -> Rows,
    @ViewBuilder detail: () -> Detail
  ) -> some View {
    HStack(spacing: 0) {
      resultsScrollView(content: rows)
        .frame(width: LauncherLayout.splitListWidth)
      Divider()
      detail().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func resultsScrollView<Content: View>(
    horizontalPadding: CGFloat = LauncherLayout.resultsPadding,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: LauncherLayout.resultSpacing) {
          content()
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, LauncherLayout.resultsPadding)
      }
      .scrollIndicators(.hidden)
      .onChange(of: store.selectionScrollRequest) {
        guard let selectedID = store.selectedResultID else {
          return
        }
        proxy.scrollTo(selectedID, anchor: .center)
      }
    }
  }

  private func emojiInlineBar(_ emoji: Emoji) -> some View {
    HStack(spacing: 8) {
      Text(emoji.name)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(.primary.opacity(0.88))
        .lineLimit(1)

      Spacer(minLength: 8)

      if emoji.supportsSkinToneCycling {
        InlineSecondaryHint(keys: "⌥T", title: "Tone")
      }

      if store.pastesIntoPreviousApp {
        InlineSecondaryHint(keys: "⌘↵", title: "Copy")
      }

      InlineActionPill(title: store.clipboardActionTitle)
    }
    .padding(.horizontal, 10)
    .frame(height: LauncherLayout.emojiInlineBarHeight - 4)
    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  @ViewBuilder
  private func fileDetailPane(_ file: FileSearchResult?) -> some View {
    if let file {
      let icon = NSWorkspace.shared.icon(forFile: file.url.path)
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 11) {
          Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 40, height: 40)

          VStack(alignment: .leading, spacing: 2) {
            Text(file.displayName)
              .font(.system(size: 13.5, weight: .semibold))
              .foregroundStyle(.primary)
              .lineLimit(2)

            Text(file.isDirectory ? "Folder" : "File")
              .font(.system(size: 11.5))
              .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Spacer(minLength: 0)

        VStack(spacing: 5) {
          detailMetadataRow("Location", value: file.parentPath)
          if let modificationDate = file.modificationDate {
            detailMetadataRow(
              "Modified",
              value: modificationDate.formatted(date: .abbreviated, time: .shortened)
            )
          }
        }

        Divider()

        HStack(spacing: 8) {
          InlineSecondaryHint(keys: "⌘↵", title: "Reveal")
          Spacer(minLength: 4)
          InlineActionPill(title: "Open")
        }
      }
      .padding(12)
      .background(.black.opacity(0.06))
    }
  }

  private func detailMetadataRow(_ label: String, value: String) -> some View {
    HStack(spacing: 10) {
      Text(label)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)

      Spacer(minLength: 8)

      Text(value)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.primary.opacity(0.86))
        .lineLimit(1)
        .truncationMode(.middle)
    }
  }

  private func loadingState(_ message: String) -> some View {
    minimalState {
      ProgressView()
        .controlSize(.small)
      Text(message)
    }
  }

  private func errorState(_ message: String, retry: @escaping () -> Void) -> some View {
    minimalState {
      Image(systemName: "exclamationmark.triangle")
      Text(message)
        .multilineTextAlignment(.center)
        .lineLimit(2)
      Button("Try Again", action: retry)
        .controlSize(.small)
    }
  }

  private func emptyState(systemImage: String, message: String) -> some View {
    minimalState {
      Image(systemName: systemImage)
      Text(message)
    }
  }

  private func minimalState<Content: View>(
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(spacing: 6) {
      content()
    }
    .font(.callout)
    .foregroundStyle(.secondary)
    .padding(.horizontal, 32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
