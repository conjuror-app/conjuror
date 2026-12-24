import AppKit
import Darwin

@main
enum ConjurorApp {
  @MainActor
  static func main() {
    if let status = ShortcutCatalogProcess.runHelperIfRequested() {
      Darwin.exit(status)
    }

    #if DEBUG
    if let status = SnapshotRunner.runIfRequested() {
      Darwin.exit(status)
    }
    #endif

    UserDefaults.standard.register(defaults: ["NSAutoFillHeuristicsEnabled": false])

    let application = NSApplication.shared
    let appController = AppController()
    application.delegate = appController
    withExtendedLifetime(appController) {
      application.run()
    }
  }
}
