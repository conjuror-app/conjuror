import AppKit

@MainActor
protocol ClipboardPasteboard: AnyObject {
  var changeCount: Int { get }
  var typeIdentifiers: [String] { get }
  var pasteboardSource: String? { get }

  func capturePayload(using policy: ClipboardCapturePolicy) -> CapturedClipboardPayload?
}

@MainActor
final class ClipboardMonitor {
  private static let pollInterval: TimeInterval = 0.25

  static func frontmostSource() -> ClipboardSource? {
    guard let application = NSWorkspace.shared.frontmostApplication else { return nil }

    return ClipboardSource(
      name: application.localizedName,
      bundleIdentifier: application.bundleIdentifier,
      bundlePath: application.bundleURL?.canonicalFileURL.path
    )
  }

  var isPaused = false {
    didSet {
      if oldValue, !isPaused {
        lastChangeCount = pasteboard.changeCount
      }
    }
  }

  private let pasteboard: ClipboardPasteboard
  private let policy = ClipboardCapturePolicy()
  private let currentSource: @MainActor () -> ClipboardSource?
  private let onCapture: @MainActor (CapturedClipboardPayload, ClipboardSource?) -> Void
  private var lastChangeCount: Int
  private var ignoredChangeCount: Int?
  private var timer: Timer?

  init(
    pasteboard: ClipboardPasteboard = GeneralClipboardPasteboard(),
    currentSource: @escaping @MainActor () -> ClipboardSource? = ClipboardMonitor.frontmostSource,
    onCapture: @escaping @MainActor (CapturedClipboardPayload, ClipboardSource?) -> Void
  ) {
    self.pasteboard = pasteboard
    self.currentSource = currentSource
    self.onCapture = onCapture
    lastChangeCount = pasteboard.changeCount
  }

  func start() {
    guard timer == nil else { return }

    lastChangeCount = pasteboard.changeCount
    let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.checkForChanges() }
    }
    timer.tolerance = Self.pollInterval / 2
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  func stop() {
    timer?.invalidate()
    timer = nil
  }

  func ignore(changeCount: Int) {
    ignoredChangeCount = changeCount
  }

  func checkForChanges() {
    let changeCount = pasteboard.changeCount

    guard changeCount != lastChangeCount else { return }

    lastChangeCount = changeCount

    if ignoredChangeCount == changeCount {
      ignoredChangeCount = nil

      return
    }

    guard !isPaused else { return }

    let source = currentSource()

    guard
      policy.allowsReading(
        types: pasteboard.typeIdentifiers,
        source: source,
        pasteboardSource: pasteboard.pasteboardSource
      ),
      let payload = pasteboard.capturePayload(using: policy),
      pasteboard.changeCount == changeCount
    else { return }

    onCapture(payload, source)
  }
}

final class GeneralClipboardPasteboard: ClipboardPasteboard {
  private static let sourceType = NSPasteboard.PasteboardType("org.nspasteboard.source")
  private let pasteboard = NSPasteboard.general

  var changeCount: Int { pasteboard.changeCount }
  var typeIdentifiers: [String] { pasteboard.types?.map(\.rawValue) ?? [] }
  var pasteboardSource: String? { pasteboard.string(forType: Self.sourceType) }

  func capturePayload(using policy: ClipboardCapturePolicy) -> CapturedClipboardPayload? {
    guard let items = pasteboard.pasteboardItems,
      !items.isEmpty,
      items.count <= ClipboardCapturePolicy.maximumFileCount
    else { return nil }

    var hasFiles = false
    for item in items {
      let itemTypes = item.types.map(\.rawValue)
      if itemTypes.contains(where: policy.isPrivateName) { return nil }
      if itemTypes.contains(ClipboardCapturePolicy.fileURLType) { hasFiles = true }
    }

    if hasFiles {
      var paths = [String]()
      for item in items {
        guard let urlString = item.string(forType: .fileURL),
          let url = URL(string: urlString),
          url.isFileURL
        else { return nil }
        let path = url.standardizedFileURL.path
        guard path.hasPrefix("/") else { return nil }
        paths.append(path)
      }
      return paths.isEmpty ? nil : .files(paths)
    }

    guard items.count == 1, let item = items.first else { return nil }

    for imageType in ClipboardCapturePolicy.supportedImageTypes {
      let pasteboardType = NSPasteboard.PasteboardType(imageType)
      if item.types.contains(pasteboardType),
        let data = policy.capturedImageData(item.data(forType: pasteboardType))
      {
        return .image(formatType: imageType, data: data)
      }
    }

    let rawText =
      item.string(forType: .string)
      ?? item.string(forType: NSPasteboard.PasteboardType(ClipboardCapturePolicy.urlType))
    guard let text = policy.capturedText(rawText) else { return nil }

    var formats = [String: Data]()
    for richType in ClipboardCapturePolicy.supportedRichTextTypes {
      let pasteboardType = NSPasteboard.PasteboardType(richType)
      if item.types.contains(pasteboardType),
        let data = policy.capturedRichFormatData(item.data(forType: pasteboardType))
      {
        formats[richType] = data
      }
    }

    return .text(text, formats: formats)
  }
}
