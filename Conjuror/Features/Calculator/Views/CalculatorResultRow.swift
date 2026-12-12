import SwiftUI

struct CalculatorResultRow: View {
  let result: CalculatorResult
  let isSelected: Bool
  let onHover: () -> Void
  let onCopy: () -> Void

  var body: some View {
    Button(action: onCopy) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(result.display)
            .font(.system(size: 20, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

          Text(subtitle)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }

        Spacer(minLength: 8)

        InlineActionPill(title: "Copy")
          .opacity(isSelected ? 1 : 0.65)
      }
      .padding(.horizontal, LauncherLayout.resultHorizontalPadding)
      .frame(height: LauncherLayout.calculatorCardHeight)
      .contentShape(Rectangle())
      .background {
        let shape = RoundedRectangle(
          cornerRadius: LauncherLayout.resultCornerRadius,
          style: .circular
        )
        shape
          .fill(Color.primary.opacity(isSelected ? 0.11 : 0.04))
          .overlay {
            shape.strokeBorder(
              Color.primary.opacity(isSelected ? 0.14 : 0.06),
              lineWidth: 0.5
            )
          }
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHint("Copies the result")
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    .onHover { isHovering in
      if isHovering { onHover() }
    }
    .help("Copy " + result.copyText)
  }

  private var subtitle: String {
    let source = result.sourceDisplay ?? result.expression
    if let targetBadge = result.targetBadge {
      return "\(source) · \(targetBadge)"
    }
    return source
  }

  private var accessibilityLabel: String {
    ["Calculator result", result.display, result.targetBadge]
      .compactMap { $0 }
      .joined(separator: " ")
  }
}
