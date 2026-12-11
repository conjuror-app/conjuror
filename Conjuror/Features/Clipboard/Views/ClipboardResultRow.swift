import SwiftUI

struct ClipboardResultRow: View {
  let item: ClipboardItem
  let isSelected: Bool
  let actionTitle: String
  let onHover: () -> Void
  let onSelect: () -> Void

  var body: some View {
    SelectableResultRow(
      isSelected: isSelected,
      accessibilityLabel: item.preview,
      accessibilityHint: "\(actionTitle)s the copied text",
      help: actionTitle,
      action: onSelect,
      onHover: onHover
    ) {
      LauncherIconBadge(systemImage: "doc.on.clipboard")

      Text(item.preview)
        .font(.system(size: LauncherLayout.resultFontSize, weight: .medium))
        .foregroundStyle(.primary)
        .lineLimit(1)
        .truncationMode(.tail)

      Spacer(minLength: 4)
    }
  }
}
