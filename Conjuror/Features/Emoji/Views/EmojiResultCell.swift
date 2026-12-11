import SwiftUI

struct EmojiResultCell: View {
  let emoji: Emoji
  let isSelected: Bool
  let onHover: () -> Void
  let onChoose: () -> Void

  var body: some View {
    Button(action: onChoose) {
      Text(emoji.value)
        .font(.system(size: LauncherLayout.emojiFontSize))
        .frame(maxWidth: .infinity)
        .frame(height: LauncherLayout.emojiRowHeight)
        .background {
          let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
          if isSelected {
            shape
              .fill(Color.primary.opacity(0.12))
              .overlay {
                shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
              }
          }
        }
    }
    .buttonStyle(.plain)
    .onHover { isHovering in
      if isHovering { onHover() }
    }
    .help(emoji.name)
    .accessibilityLabel(emoji.name)
    .accessibilityHint("Pastes or copies the emoji")
  }
}
