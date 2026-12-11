import AppKit
import SwiftUI

struct QuicklinkResultRow: View {
  let match: QuicklinkMatcher.Match
  let isWebSearch: Bool
  let isSelected: Bool
  let onHover: () -> Void
  let onOpen: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: title,
      accessibilityHint: "Opens the link",
      help: title,
      action: onOpen,
      onHover: onHover
    ) {
      icon
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)

      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(title)
          .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
          .foregroundStyle(.primary)
          .lineLimit(1)

        if !isWebSearch, quicklink.acceptsQuery, !match.argument.isEmpty {
          Text("for “\(match.argument)”")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      if !isWebSearch, let keyword = quicklink.keyword {
        InlineAliasTag(text: keyword)
      }

      Spacer(minLength: 8)

      if isSelected {
        HStack(spacing: 7) {
          if isWebSearch {
            InlineSecondaryHint(keys: "⌥↩")
              .accessibilityLabel("Option-Return")
          }
          InlineActionPill(title: isWebSearch ? "Search" : "Open Link")
        }
      } else {
        Text(quietMetadata)
          .font(.system(size: 11.5))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
      }
    }
  }

  private var quicklink: Quicklink { match.quicklink }

  private var title: String {
    isWebSearch ? "Search \(quicklink.name) for “\(match.argument)”" : quicklink.name
  }

  private var quietMetadata: String {
    if isWebSearch { return "Web" }
    if let host = quicklink.url(argument: "")?.host(percentEncoded: false), !host.isEmpty {
      return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
    return "Link"
  }

  @ViewBuilder
  private var icon: some View {
    if let applicationURL {
      Image(nsImage: ApplicationIconCache.shared.icon(for: applicationURL))
        .resizable()
        .interpolation(.high)
    } else {
      Image(systemName: "globe")
        .resizable()
        .scaledToFit()
        .padding(3)
        .foregroundStyle(.secondary)
    }
  }

  private var applicationURL: URL? {
    switch quicklink.target {
    case .application(let path):
      URL(fileURLWithPath: path)
    case .defaultApplication:
      quicklink.url(argument: "").flatMap(NSWorkspace.shared.urlForApplication(toOpen:))
    }
  }
}
