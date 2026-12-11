import SwiftUI

struct ShortcutResultRow: View {
  let shortcut: AppleShortcut
  let isSelected: Bool
  let onHover: () -> Void
  let onRun: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: shortcut.name,
      accessibilityHint: "Runs the shortcut",
      help: "Run \(shortcut.name)",
      action: onRun,
      onHover: onHover
    ) {
      shortcutIcon

      Text(shortcut.name)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)

      Spacer(minLength: 8)

      if isSelected {
        InlineActionPill(title: "Run")
      }
    }
  }

  @ViewBuilder private var shortcutIcon: some View {
    if let iconData = shortcut.iconData,
      let icon = NSImage(data: iconData)
    {
      Image(nsImage: icon)
        .resizable()
        .interpolation(.high)
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
    } else {
      LauncherIconBadge(
        systemImage: "square.stack.3d.up.fill",
        foreground: .purple,
        background: Color.purple.opacity(0.15),
        border: Color.purple.opacity(0.25)
      )
    }
  }
}
