import SwiftUI

struct SystemCommandResultRow: View {
  let command: SystemCommand
  let isSelected: Bool
  let isArmed: Bool
  let onHover: () -> Void
  let onRun: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      isDestructive: isArmed,
      accessibilityLabel: isArmed
        ? "\(command.title), \(command.confirmationTitle)" : command.title,
      accessibilityHint: isArmed
        ? "Press Return again to confirm"
        : command.requiresConfirmation
          ? "Asks for confirmation before running" : "Runs the command",
      help: command.title,
      action: onRun,
      onHover: onHover
    ) {
      LauncherIconBadge(
        systemImage: command.systemImage,
        foreground: isArmed ? .red : .primary.opacity(0.85),
        background: isArmed ? Color.red.opacity(0.15) : Color.primary.opacity(0.08),
        border: isArmed ? Color.red.opacity(0.32) : Color.primary.opacity(0.10)
      )

      Text(command.title)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(isArmed ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .lineLimit(1)

      Spacer(minLength: 8)

      if isArmed {
        HStack(spacing: 7) {
          InlineSecondaryHint(keys: "Esc", title: "Cancel")
          InlineActionPill(title: "Confirm \(command.title)", isDestructive: true)
        }
      } else if isSelected {
        InlineActionPill(title: "Run")
      } else if command.requiresConfirmation {
        Text("Asks to confirm")
          .font(.system(size: 11.5))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
      }
    }
  }
}
