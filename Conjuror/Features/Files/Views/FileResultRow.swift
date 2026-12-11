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
    .modifier(ResultRowSurface(isSelected: isSelected))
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
