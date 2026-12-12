import SwiftUI

struct LauncherSurfaceModifier: ViewModifier {
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: LauncherLayout.cornerRadius, style: .circular)
    content
      .glassEffect(.regular, in: shape)
      .clipShape(shape)
  }
}
