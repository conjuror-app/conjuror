import AppKit
import Testing

@testable import Conjuror

@Suite("Launcher Window Geometry")
struct LauncherWindowGeometryTests {
  @Test("Centered frames use visible-frame coordinates")
  func testCenteredFrame() {
    let visibleFrame = NSRect(x: 1_000, y: 50, width: 800, height: 600)

    let frame = LauncherWindowGeometry.centeredFrame(
      size: NSSize(width: 540, height: 54),
      visibleFrame: visibleFrame
    )

    #expect(frame.origin.x == 1_130)
    #expect(frame.origin.y == 473)
  }

  @Test("Resized frames keep the top edge and stay visible")
  func testResizeKeepsTopEdge() {
    let visibleFrame = NSRect(x: 0, y: 40, width: 1_000, height: 600)
    let currentFrame = NSRect(x: 230, y: 400, width: 540, height: 54)

    let frame = LauncherWindowGeometry.resizedFrame(
      currentFrame: currentFrame,
      targetSize: NSSize(width: 540, height: 400),
      visibleFrame: visibleFrame
    )

    #expect(frame.maxY == currentFrame.maxY)
    #expect(frame.minY >= visibleFrame.minY)
  }

  @Test("Window frames are constrained to small visible frames")
  func testSmallScreen() {
    let visibleFrame = NSRect(x: 100, y: 200, width: 400, height: 300)

    let frame = LauncherWindowGeometry.centeredFrame(
      size: NSSize(width: 540, height: 500),
      visibleFrame: visibleFrame
    )

    #expect(frame == visibleFrame)
  }
}
