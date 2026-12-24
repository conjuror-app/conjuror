import AppKit
import SwiftUI

struct ClipboardResultRow: View {
  let item: ClipboardItem
  let previewImageData: Data?
  let isSelected: Bool
  let actionTitle: String
  let onHover: () -> Void
  let onSelect: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: item.preview,
      accessibilityHint: "\(actionTitle)s the copied item",
      help: actionTitle,
      action: onSelect,
      onHover: onHover
    ) {
      thumbnail

      Text(item.preview)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)
        .truncationMode(.tail)

      Spacer(minLength: 4)

      if item.isPinned {
        Image(systemName: "pin.fill")
          .font(.system(size: 10))
          .foregroundStyle(.secondary)
          .accessibilityLabel("Pinned")
      }

      Text(item.compactAgeDescription)
        .font(.system(size: 10.5, design: .monospaced))
        .foregroundStyle(.tertiary)
        .lineLimit(1)
    }
  }

  @ViewBuilder
  private var thumbnail: some View {
    if let color = item.color {
      RoundedRectangle(cornerRadius: 6, style: .continuous)
        .fill(
          Color(
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
          )
        )
        .overlay {
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(.primary.opacity(0.22), lineWidth: 0.5)
        }
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
    } else {
      switch item.content {
      case .image:
        if let previewImageData, let image = NSImage(data: previewImageData) {
          Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
          LauncherIconBadge(systemImage: "photo")
        }

      case .files(let paths):
        if paths.count == 1, let path = paths.first {
          Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
        } else if paths.count > 1 {
          ZStack {
            Image(nsImage: NSWorkspace.shared.icon(forFile: paths[1]))
              .resizable()
              .interpolation(.high)
              .scaledToFit()
              .frame(width: 17, height: 17)
              .offset(x: 3, y: -2)
            Image(nsImage: NSWorkspace.shared.icon(forFile: paths[0]))
              .resizable()
              .interpolation(.high)
              .scaledToFit()
              .frame(width: 18, height: 18)
              .offset(x: -2, y: 2)
          }
          .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
        } else {
          LauncherIconBadge(systemImage: "doc")
        }

      case .text:
        if item.kind == .emails {
          LauncherIconBadge(systemImage: "envelope")
        } else if let bundlePath = item.source?.bundlePath {
          Image(nsImage: ApplicationIconCache.shared.icon(for: URL(fileURLWithPath: bundlePath)))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
        } else {
          LauncherIconBadge(systemImage: item.kind == .links ? "link" : "doc.on.clipboard")
        }
      }
    }
  }
}
