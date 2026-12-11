import AppKit
import SwiftUI

struct FileResultRow: View {
  let result: FileSearchResult
  let isSelected: Bool
  let onHover: () -> Void
  let onOpen: () -> Void

  var body: some View {
    HStack(spacing: 9) {
      Image(nsImage: icon)
        .resizable()
        .scaledToFit()
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)

      Text(result.displayName)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)

      Spacer(minLength: 4)
    }
    .padding(.horizontal, 10)
    .frame(height: LauncherLayout.resultRowHeight)
    .background {
      let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
      if isSelected {
        shape
          .fill(Color.primary.opacity(0.11))
          .overlay {
            shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
          }
      }
    }
    .contentShape(Rectangle())
    .onHover { hovering in
      if hovering { onHover() }
    }
    .onTapGesture(count: 2, perform: onOpen)
    .help(result.url.path)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(result.displayName)
    .accessibilityValue(result.url.path)
    .accessibilityHint("Opens the file or folder")
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    .accessibilityAction { onOpen() }
  }

  private var icon: NSImage {
    let icon = NSWorkspace.shared.icon(forFile: result.url.path)
    icon.size = NSSize(width: 32, height: 32)
    return icon
  }
}
