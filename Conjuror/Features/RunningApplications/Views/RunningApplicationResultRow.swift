import SwiftUI

struct RunningApplicationResultRow: View {
  let application: RunningApplication
  let isSelected: Bool
  let onHover: () -> Void
  let onSwitch: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: application.isHidden
        ? "\(application.displayName), hidden" : application.displayName,
      accessibilityHint: "Switches to the application",
      help: "Switch to \(application.displayName)",
      action: onSwitch,
      onHover: onHover
    ) {
      Image(nsImage: application.icon)
        .resizable()
        .interpolation(.high)
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
        .opacity(application.isHidden ? 0.5 : 1)

      Text(application.displayName)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)

      Spacer(minLength: 8)

      if isSelected {
        HStack(spacing: 7) {
          InlineSecondaryHint(keys: "⌘H", title: "Hide")
          InlineSecondaryHint(keys: "⌘⌫", title: "Quit")
          InlineActionPill(title: "Switch")
        }
      } else if application.isHidden {
        Text("Hidden")
          .font(.system(size: 11.5))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
      }
    }
  }
}
