import SwiftUI

struct LauncherSurfaceModifier: ViewModifier {
  let appearance: LauncherAppearance

  private var cornerRadius: CGFloat {
    LauncherLayout(appearance: appearance).cornerRadius
  }

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    content
      .glassEffect(.regular, in: shape)
      .clipShape(shape)
  }
}
