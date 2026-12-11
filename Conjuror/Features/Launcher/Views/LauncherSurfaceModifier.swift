import SwiftUI

struct LauncherSurfaceModifier: ViewModifier {
  let isExpanded: Bool

  private var cornerRadius: CGFloat {
    isExpanded ? LauncherLayout.cornerRadius : LauncherLayout.collapsedCornerRadius
  }

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    content
      .background {
        if !isExpanded {
          shape.fill(.thinMaterial)
        }
      }
      .glassEffect(.regular, in: shape)
      .clipShape(shape)
  }
}
