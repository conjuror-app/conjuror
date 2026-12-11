import SwiftUI

struct ApplicationResultRow: View {
  let application: InstalledApplication
  let alias: String?
  let isSelected: Bool
  let onHover: () -> Void
  let onOpen: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: alias.map { "\(application.displayName), alias \($0)" }
        ?? application.displayName,
      accessibilityHint: application.isSystemSettingsItem
        ? "Opens this section in System Settings"
        : "Opens the application",
      help: "Open \(application.displayName)",
      action: onOpen,
      onHover: onHover
    ) {
      Image(nsImage: application.icon)
        .resizable()
        .interpolation(.high)
        .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)

      Text(application.displayName)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)

      if let alias {
        InlineAliasTag(text: alias)
      }

      Spacer(minLength: 8)

      if isSelected {
        HStack(spacing: 7) {
          if !application.isSystemSettingsItem {
            InlineSecondaryHint(keys: "⌘↵", title: "Reveal")
          }
          InlineActionPill(title: "Open")
        }
      } else if application.isSystemSettingsItem {
        Text("System Settings")
          .font(.system(size: 11.5))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
      }
    }
  }
}
