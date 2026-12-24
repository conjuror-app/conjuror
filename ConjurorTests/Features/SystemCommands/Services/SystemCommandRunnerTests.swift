import CoreServices
import Foundation
import Testing

@testable import Conjuror

@Suite("System Command Runner")
struct SystemCommandRunnerTests {
  @Test("Eject All Disks keeps removable and ejectable volumes except the startup disk")
  func testEjectableVolumes() {
    let volumes = [
      volume("Macintosh HD", isRootFileSystem: true),
      volume("Data"),
      volume("Installer", isEjectable: true),
      volume("Card", isRemovable: true),
      volume("Root Image", isEjectable: true, isRootFileSystem: true),
    ]

    #expect(
      SystemCommandRunner.ejectableVolumes(from: volumes).map(\.lastPathComponent)
        == ["Installer", "Card"]
    )
  }

  @Test("Apple event consent errors name the app to allow in Automation settings")
  func testPermissionErrors() {
    #expect(
      SystemAppleEvents.error(code: Int(errAEEventNotPermitted), target: .finder)
        == .permissionDenied(appName: "Finder")
    )
    #expect(
      SystemAppleEvents.error(code: -10004, target: .systemEvents)
        == .permissionDenied(appName: "System Events")
    )
    #expect(SystemAppleEvents.error(code: -600, target: .finder) == .failed(code: -600))
  }

  @Test("Window layout geometry computes left, right, center, and maximize frames")
  func testWindowLayoutGeometry() {
    let visible = CGRect(x: 0, y: 25, width: 1441, height: 875)
    let current = CGRect(x: 100, y: 100, width: 600, height: 400)

    #expect(
      WindowManager.targetFrame(for: .leftHalf, currentFrame: current, visibleArea: visible)
        == CGRect(x: 0, y: 25, width: 720, height: 875)
    )
    #expect(
      WindowManager.targetFrame(for: .rightHalf, currentFrame: current, visibleArea: visible)
        == CGRect(x: 720, y: 25, width: 721, height: 875)
    )
    #expect(
      WindowManager.targetFrame(for: .center, currentFrame: current, visibleArea: visible)
        == CGRect(x: 421, y: 263, width: 600, height: 400)
    )
    #expect(
      WindowManager.targetFrame(for: .maximize, currentFrame: current, visibleArea: visible)
        == visible
    )
  }

  @Test("Window display selection picks the screen with maximum overlap and converts coordinates")
  func testWindowScreenSelection() {
    let primary = WindowManager.axVisibleFrame(
      forAppKitVisibleFrame: CGRect(x: 0, y: 40, width: 1440, height: 835),
      primaryScreenHeight: 900
    )
    #expect(primary == CGRect(x: 0, y: 25, width: 1440, height: 835))

    let secondary = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    let spanningWindow = CGRect(x: 1300, y: 100, width: 800, height: 500)
    #expect(
      WindowManager.bestVisibleArea(forWindowFrame: spanningWindow, among: [primary, secondary])
        == secondary
    )
  }

  private func volume(
    _ name: String,
    isEjectable: Bool = false,
    isRemovable: Bool = false,
    isRootFileSystem: Bool = false
  ) -> SystemCommandRunner.Volume {
    SystemCommandRunner.Volume(
      url: URL(fileURLWithPath: "/Volumes/\(name)"),
      isEjectable: isEjectable,
      isRemovable: isRemovable,
      isRootFileSystem: isRootFileSystem
    )
  }
}
