#if DEBUG
import AppKit
import Foundation
import SwiftUI

@MainActor
enum SnapshotRunner {
  static let scenes = [
    "collapsed",
    "apps",
    "window-commands",
    "calculator",
    "emoji",
    "clipboard-image",
    "clipboard-color",
    "clipboard-files",
    "clipboard-empty",
  ]

  static func runIfRequested(arguments: [String] = CommandLine.arguments) -> Int32? {
    if let outputDirectory = argumentValue("--snap-all", in: arguments) {
      let application = NSApplication.shared
      application.setActivationPolicy(.prohibited)
      application.appearance = NSAppearance(named: .darkAqua)
      let directoryURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
      do {
        try FileManager.default.createDirectory(
          at: directoryURL,
          withIntermediateDirectories: true
        )
        for scene in scenes {
          let destination = directoryURL.appendingPathComponent("\(scene).png")
          try render(scene: scene, to: destination)
        }
        return 0
      } catch {
        fputs("Snapshot capture failed: \(error.localizedDescription)\n", stderr)
        return 1
      }
    }

    guard let scene = argumentValue("--scene", in: arguments),
      let snapPath = argumentValue("--snap", in: arguments)
    else {
      return nil
    }

    guard scenes.contains(scene) else {
      fputs("Unknown scene: \(scene)\nAvailable: \(scenes.joined(separator: ", "))\n", stderr)
      return 2
    }

    let application = NSApplication.shared
    application.setActivationPolicy(.prohibited)
    application.appearance = NSAppearance(named: .darkAqua)

    do {
      let destination = URL(fileURLWithPath: snapPath)
      try FileManager.default.createDirectory(
        at: destination.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try render(scene: scene, to: destination)
      return 0
    } catch {
      fputs("Snapshot capture failed: \(error.localizedDescription)\n", stderr)
      return 1
    }
  }

  private static func argumentValue(_ flag: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else {
      return nil
    }
    return arguments[index + 1]
  }

  private static func render(scene: String, to destination: URL) throws {
    let suiteName = "dev.tombell.conjuror.snapshot.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let settings = SettingsStore(userDefaults: defaults)
    settings.setClipboardHistoryEnabled(true)
    if scene == "clipboard-empty" {
      settings.setClipboardRecordingPaused(true)
    }

    let hotKeyStore = HotKeyStore(settingsStore: settings, onHotKeyPressed: { _ in })
    let (store, history) = makeFixtureStore(scene: scene, settings: settings, defaults: defaults)
    _ = history

    var measuredHeight = LauncherLayout.collapsedHeight
    let rootView = LauncherView(
      store: store,
      settingsStore: settings,
      hotKeyStore: hotKeyStore,
      onHide: {},
      onHeightChange: { height in measuredHeight = height }
    )
    .background(
      RoundedRectangle(cornerRadius: LauncherLayout.cornerRadius, style: .circular)
        .fill(Color(red: 0.12, green: 0.12, blue: 0.14))
        .padding(LauncherLayout.windowMargin)
    )
    .preferredColorScheme(.dark)

    let hostingView = NSHostingView(rootView: rootView)
    let fittingSize = hostingView.fittingSize
    let size = NSSize(
      width: max(fittingSize.width, LauncherLayout.width + LauncherLayout.windowMargin * 2),
      height: max(fittingSize.height, measuredHeight + LauncherLayout.windowMargin * 2)
    )
    hostingView.frame = NSRect(origin: .zero, size: size)

    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    window.backgroundColor = .clear
    window.isOpaque = false
    let darkAppearance = NSAppearance(named: .darkAqua)!
    window.appearance = darkAppearance
    window.contentView = hostingView
    hostingView.appearance = darkAppearance
    hostingView.layoutSubtreeIfNeeded()

    let pixelWidth = Int(size.width * 2)
    let pixelHeight = Int(size.height * 2)
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelWidth,
        pixelsHigh: pixelHeight,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
      )
    else {
      throw SnapshotError.renderFailed
    }
    bitmap.size = size
    darkAppearance.performAsCurrentDrawingAppearance {
      hostingView.cacheDisplay(in: hostingView.bounds, to: bitmap)
    }

    guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
      throw SnapshotError.renderFailed
    }

    try pngData.write(to: destination, options: .atomic)
  }

  private static func makeFixtureStore(
    scene: String,
    settings: SettingsStore,
    defaults: UserDefaults
  ) -> (LauncherStore, ClipboardHistoryStore) {
    let now = Date()
    let safariPath =
      FileManager.default.fileExists(
        atPath: "/System/Cryptexes/App/System/Applications/Safari.app"
      )
      ? "/System/Cryptexes/App/System/Applications/Safari.app"
      : "/Applications/Safari.app"
    let safari = InstalledApplication(
      displayName: "Safari",
      bundleIdentifier: "com.apple.Safari",
      url: URL(fileURLWithPath: safariPath)
    )
    let systemSettings = InstalledApplication(
      displayName: "System Settings",
      bundleIdentifier: "com.apple.systempreferences",
      url: URL(fileURLWithPath: "/System/Applications/System Settings.app")
    )
    let notes = InstalledApplication(
      displayName: "Notes",
      bundleIdentifier: "com.apple.Notes",
      url: URL(fileURLWithPath: "/System/Applications/Notes.app")
    )
    let preview = InstalledApplication(
      displayName: "Preview",
      bundleIdentifier: "com.apple.Preview",
      url: URL(fileURLWithPath: "/System/Applications/Preview.app")
    )

    let runningStub = SnapshotRunningController(candidatesList: [
      RunningApplicationCandidate(
        processIdentifier: 101,
        localizedName: "Safari",
        bundleIdentifier: "com.apple.Safari",
        bundleURL: safari.url,
        isRegular: true,
        isHidden: false,
        isTerminated: false
      )
    ])

    let history = ClipboardHistoryStore(directoryURL: nil, now: { now })
    var imageItemID: String?
    var colorItemID: String?
    var filesItemID: String?

    if scene.hasPrefix("clipboard"), scene != "clipboard-empty" {
      let email = history.record(
        "studio@example.com",
        source: ClipboardSource(
          name: "Mail",
          bundleIdentifier: "com.apple.mail",
          bundlePath: "/System/Applications/Mail.app"
        )
      )
      _ = email

      let color = history.record(
        "#FF723E",
        source: ClipboardSource(
          name: "Digital Color Meter",
          bundleIdentifier: "com.apple.DigitalColorMeter"
        )
      )
      colorItemID = color?.id

      _ = history.record(
        "https://github.com/conjuror-app/conjuror",
        source: ClipboardSource(
          name: "Safari",
          bundleIdentifier: "com.apple.Safari",
          bundlePath: safari.url.path
        )
      )

      if let note = history.record(
        "Use the sunset palette for Friday's demo release.",
        source: ClipboardSource(
          name: "Notes",
          bundleIdentifier: "com.apple.Notes",
          bundlePath: notes.url.path
        )
      ) {
        history.togglePin(id: note.id)
      }

      let files = history.record(
        .files(["/System/Applications/Notes.app", safariPath]),
        source: ClipboardSource(
          name: "Finder",
          bundleIdentifier: "com.apple.finder"
        )
      )
      filesItemID = files?.id

      if let image = history.record(
        .image(formatType: "public.png", data: makeGradientPNGData()),
        source: ClipboardSource(
          name: "Preview",
          bundleIdentifier: "com.apple.Preview",
          bundlePath: preview.url.path
        )
      ) {
        history.setOCRText("Conjuror Launch Demo 2026", for: image.id)
        imageItemID = image.id
      }
    }

    let emojiHistory = EmojiHistoryStore(userDefaults: defaults)
    for glyph in ["😍", "🎉", "🔥", "👍", "❤️", "😂"] {
      if let emoji = Emoji.byValue[glyph] { emojiHistory.record(emoji) }
    }

    let store = LauncherStore(
      settingsStore: settings,
      catalog: SnapshotApplicationCatalog(applications: [safari, systemSettings, notes, preview]),
      launchHistory: RecencyStore.applicationLaunches(userDefaults: defaults),
      applicationQueryHistory: QueryHistoryStore.applicationLaunches(userDefaults: defaults),
      shortcutRunHistory: RecencyStore.shortcutRuns(userDefaults: defaults),
      shortcutQueryHistory: QueryHistoryStore.shortcutRuns(userDefaults: defaults),
      emojiHistory: emojiHistory,
      runningApplicationController: runningStub,
      quicklinkHistory: RecencyStore.quicklinkOpens(userDefaults: defaults),
      clipboardHistory: history
    )

    store.prepareForActivation(mode: .applications)
    store.loadApplications()
    let loadDeadline = Date().addingTimeInterval(2)
    while store.isLoading, Date() < loadDeadline {
      RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
    }

    switch scene {
    case "collapsed":
      store.updateQuery("")
    case "apps":
      store.updateQuery("s")
    case "window-commands":
      store.updateQuery("half")
    case "calculator":
      store.updateQuery("100 km to miles")
    case "emoji":
      store.updateQuery(":waving hand")
    case "clipboard-image":
      store.updateQuery("#")
      if let imageItemID { store.select(.clipboardItem(imageItemID)) }
    case "clipboard-color":
      store.updateQuery("#")
      if let colorItemID { store.select(.clipboardItem(colorItemID)) }
    case "clipboard-files":
      store.updateQuery("#")
      if let filesItemID { store.select(.clipboardItem(filesItemID)) }
    case "clipboard-empty":
      store.updateQuery("#")
    default:
      break
    }

    return (store, history)
  }

  private static func makeGradientPNGData() -> Data {
    let width = 320
    let height = 180
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: width,
      pixelsHigh: height,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let gradient = NSGradient(colors: [
      NSColor(calibratedRed: 0.99, green: 0.45, blue: 0.24, alpha: 1),
      NSColor(calibratedRed: 0.42, green: 0.18, blue: 0.44, alpha: 1),
    ])
    gradient?.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -45)
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:]) ?? Data()
  }
}

private struct SnapshotApplicationCatalog: ApplicationCatalogLoading {
  let applications: [InstalledApplication]

  func load() async throws -> [InstalledApplication] {
    applications
  }
}

@MainActor
private final class SnapshotRunningController: RunningApplicationControlling {
  let candidatesList: [RunningApplicationCandidate]

  init(candidatesList: [RunningApplicationCandidate]) {
    self.candidatesList = candidatesList
  }

  func candidates() -> [RunningApplicationCandidate] { candidatesList }
  func observeChanges(_ handler: @escaping @MainActor () -> Void) -> AnyObject { NSObject() }
  func activate(_ application: RunningApplication) throws {}
  func hide(_ application: RunningApplication) throws {}
  func hideOthers(except application: RunningApplication) throws {}
  func quit(_ application: RunningApplication) throws {}
  func forceQuit(_ application: RunningApplication) throws {}
  func relaunch(_ application: RunningApplication) async throws {}
}

private enum SnapshotError: LocalizedError {
  case renderFailed

  var errorDescription: String? { "Could not render snapshot bitmap." }
}
#endif
