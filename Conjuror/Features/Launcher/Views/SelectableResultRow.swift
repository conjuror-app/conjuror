import SwiftUI

struct ResultRowSurface: ViewModifier {
  let isSelected: Bool
  var isDestructive: Bool = false

  func body(content: Content) -> some View {
    content
      .padding(.horizontal, LauncherLayout.resultHorizontalPadding)
      .frame(height: LauncherLayout.resultRowHeight)
      .contentShape(Rectangle())
      .background {
        let shape = RoundedRectangle(
          cornerRadius: LauncherLayout.resultCornerRadius,
          style: .circular
        )
        if isDestructive && isSelected {
          shape
            .fill(Color.red.opacity(0.14))
            .overlay {
              shape.strokeBorder(Color.red.opacity(0.32), lineWidth: 0.5)
            }
        } else if isSelected {
          shape
            .fill(Color.primary.opacity(0.11))
            .overlay {
              shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
            }
        }
      }
  }
}

struct SelectableResultRow<Content: View>: View {
  let isSelected: Bool
  var isDestructive: Bool = false
  let accessibilityLabel: String
  let accessibilityHint: String
  let help: String
  let action: () -> Void
  let onHover: () -> Void
  @ViewBuilder let content: () -> Content

  var body: some View {
    Button(action: action) {
      HStack(spacing: 9) {
        content()
      }
      .modifier(ResultRowSurface(isSelected: isSelected, isDestructive: isDestructive))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHint(accessibilityHint)
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    .onHover { isHovering in
      if isHovering { onHover() }
    }
    .help(help)
  }
}

struct InlineActionPill: View {
  let title: String
  var isDestructive: Bool = false

  var body: some View {
    HStack(spacing: 4) {
      Text(title)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .lineLimit(1)

      Text("↵")
        .font(.system(size: 10.5, weight: .medium, design: .rounded))
        .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        .accessibilityHidden(true)
    }
    .padding(.horizontal, 8)
    .frame(height: 22)
    .background(
      isDestructive ? Color.red.opacity(0.16) : Color.primary.opacity(0.09),
      in: Capsule()
    )
  }
}

struct InlineSecondaryHint: View {
  let keys: String
  var title: String? = nil

  var body: some View {
    HStack(spacing: 4) {
      InlineKeycap(keys)

      if let title {
        Text(title)
          .font(.system(size: 11, weight: .regular))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
    }
    .accessibilityHidden(true)
  }
}

private struct InlineKeycap: View {
  let symbol: String

  init(_ symbol: String) {
    self.symbol = symbol
  }

  var body: some View {
    Text(symbol)
      .font(.system(size: 10, weight: .medium, design: .rounded))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 5)
      .frame(minWidth: 18, minHeight: 18)
      .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
      .accessibilityHidden(true)
  }
}

struct InlineAliasTag: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.system(size: 10.5, weight: .medium, design: .monospaced))
      .foregroundStyle(.secondary)
      .lineLimit(1)
      .padding(.horizontal, 6)
      .padding(.vertical, 1.5)
      .background(
        .primary.opacity(0.08),
        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
      )
      .accessibilityHidden(true)
  }
}

struct LauncherIconBadge: View {
  let systemImage: String
  var foreground: Color = .secondary
  var background: Color = .primary.opacity(0.08)
  var border: Color = .primary.opacity(0.10)

  var body: some View {
    Image(systemName: systemImage)
      .font(.system(size: 11.5, weight: .medium))
      .foregroundStyle(foreground)
      .frame(width: LauncherLayout.resultIconSize, height: LauncherLayout.resultIconSize)
      .background(
        background,
        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .strokeBorder(border, lineWidth: 0.5)
      }
  }
}
