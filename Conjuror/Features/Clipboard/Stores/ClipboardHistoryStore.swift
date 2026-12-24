import AppKit
import Combine
import CryptoKit
import Foundation
import ImageIO

@MainActor
final class ClipboardHistoryStore: ObservableObject {
  static let maximumItemCount = 1_000
  private static let inlineTextPreviewBytes = 16 * 1_024
  private static let maximumImageDimension = 16_384
  private static let previewThumbnailMaxPixelSize = 1_024

  static func defaultDirectoryURL(
    fileManager: FileManager = .default,
    bundleIdentifier: String? = Bundle.main.bundleIdentifier
  ) -> URL? {
    AppDirectories.applicationSupport(
      fileManager: fileManager,
      bundleIdentifier: bundleIdentifier
    )?
    .appendingPathComponent("clipboard", isDirectory: true)
  }

  static func legacyFileURL(
    fileManager: FileManager = .default,
    bundleIdentifier: String? = Bundle.main.bundleIdentifier
  ) -> URL? {
    AppDirectories.applicationSupport(
      fileManager: fileManager,
      bundleIdentifier: bundleIdentifier
    )?
    .appendingPathComponent("clipboard-history.json", isDirectory: false)
  }

  @Published private(set) var items = [ClipboardItem]()

  private var retention = ClipboardHistoryRetention.default
  private let directoryURL: URL?
  private let now: () -> Date
  private var inMemoryTextPayloads = [String: String]()
  private var inMemoryFormatPayloads = [String: [String: Data]]()
  private var inMemoryImagePayloads = [String: (type: String, data: Data)]()
  private let previewThumbnailCache: NSCache<NSString, NSData> = {
    let cache = NSCache<NSString, NSData>()
    cache.countLimit = 40
    return cache
  }()

  init(
    directoryURL: URL?,
    legacyFileURL: URL? = nil,
    now: @escaping () -> Date = Date.init
  ) {
    self.directoryURL = directoryURL
    self.now = now
    loadExistingEntries(legacyFileURL: legacyFileURL)
  }

  convenience init(fileURL: URL?, now: @escaping () -> Date = Date.init) {
    let directory = fileURL?.deletingPathExtension()
    self.init(directoryURL: directory, legacyFileURL: fileURL, now: now)
  }

  @discardableResult
  func record(_ text: String, source: ClipboardSource?) -> ClipboardItem? {
    record(.text(text, formats: [:]), source: source)
  }

  @discardableResult
  func record(_ payload: CapturedClipboardPayload, source: ClipboardSource?) -> ClipboardItem? {
    let date = now()
    let id = contentHash(for: payload)
    let existing = items.first { $0.id == id }

    let content: ClipboardContent
    var previewPNGData: Data?
    var longTextValue: String?
    var richFormats = [String: Data]()
    var imageBlob: (type: String, data: Data)?

    switch payload {
    case .text(let value, let formats):
      richFormats = formats
      let isLongText = value.utf8.count > Self.inlineTextPreviewBytes
      let inlineText: String
      if isLongText {
        inlineText = Self.truncatedUTF8(value, maxBytes: Self.inlineTextPreviewBytes)
        longTextValue = value
      } else {
        inlineText = value
      }
      content = .text(
        value: inlineText,
        isLongText: isLongText,
        formats: formats.keys.sorted()
      )

    case .image(let formatType, let data):
      guard let imageInfo = Self.inspectAndThumbnailImage(data: data) else { return nil }
      let fileExtension = formatType.replacingOccurrences(of: "public.", with: "")
      content = .image(
        name: "Image.\(fileExtension)",
        width: imageInfo.width,
        height: imageInfo.height,
        byteCount: data.count,
        formatType: formatType
      )
      previewPNGData = imageInfo.previewPNG
      imageBlob = (formatType, data)

    case .files(let paths):
      guard !paths.isEmpty else { return nil }
      content = .files(paths: paths)
    }

    let item = ClipboardItem(
      id: id,
      content: content,
      source: existing?.source ?? source,
      lastCopiedAt: date,
      isPinned: existing?.isPinned ?? false,
      ocrText: existing?.ocrText ?? ""
    )

    if directoryURL == nil {
      if let longTextValue {
        inMemoryTextPayloads[id] = longTextValue
      }
      if !richFormats.isEmpty {
        inMemoryFormatPayloads[id] = richFormats
      }
      if let imageBlob {
        inMemoryImagePayloads[id] = imageBlob
      }
    } else {
      guard
        persistEntry(
          item,
          longText: longTextValue,
          richFormats: richFormats,
          imageBlob: imageBlob,
          previewPNG: previewPNGData
        )
      else { return nil }
    }

    if let previewPNGData {
      previewThumbnailCache.setObject(previewPNGData as NSData, forKey: id as NSString)
    }

    var updatedItems = items.filter { $0.id != id }
    updatedItems.insert(item, at: 0)
    replaceItems(with: updatedItems)

    return item
  }

  func togglePin(id: ClipboardItem.ID) {
    guard let index = items.firstIndex(where: { $0.id == id }) else { return }

    var updated = items
    updated[index].isPinned.toggle()
    let changed = updated[index]
    items = updated
    persistEntryMetadata(changed)
  }

  func setOCRText(_ ocrText: String, for id: ClipboardItem.ID) {
    guard let index = items.firstIndex(where: { $0.id == id }) else { return }

    var updated = items
    updated[index].ocrText = ocrText
    let changed = updated[index]
    items = updated
    persistEntryMetadata(changed)
  }

  func remove(id: ClipboardItem.ID) {
    removeEntryFiles(for: id)
    inMemoryTextPayloads.removeValue(forKey: id)
    inMemoryFormatPayloads.removeValue(forKey: id)
    inMemoryImagePayloads.removeValue(forKey: id)
    previewThumbnailCache.removeObject(forKey: id as NSString)
    replaceItems(with: items.filter { $0.id != id })
  }

  func removeAll() {
    items = []
    inMemoryTextPayloads.removeAll()
    inMemoryFormatPayloads.removeAll()
    inMemoryImagePayloads.removeAll()
    previewThumbnailCache.removeAllObjects()

    guard let directoryURL, FileManager.default.fileExists(atPath: directoryURL.path) else {
      return
    }

    try? FileManager.default.removeItem(at: directoryURL)
  }

  func setRetention(_ retention: ClipboardHistoryRetention) {
    self.retention = retention
    replaceItems(with: items)
  }

  func fullText(for item: ClipboardItem) -> String? {
    switch item.content {
    case .text(let value, let isLongText, _):
      guard isLongText else { return value }
      if directoryURL == nil { return inMemoryTextPayloads[item.id] }
      guard let entryDirectory = entryDirectoryURL(for: item.id) else { return nil }
      return try? String(
        contentsOf: entryDirectory.appendingPathComponent("text.txt"),
        encoding: .utf8
      )
    case .image:
      return item.ocrText.isEmpty ? nil : item.ocrText
    case .files(let paths):
      return paths.isEmpty ? nil : paths.joined(separator: "\n")
    }
  }

  func displayText(for item: ClipboardItem) -> String {
    fullText(for: item) ?? item.text
  }

  func previewImageURL(for item: ClipboardItem) -> URL? {
    guard case .image = item.content,
      let entryDirectory = entryDirectoryURL(for: item.id)
    else { return nil }

    let url = entryDirectory.appendingPathComponent("preview.png")
    return FileManager.default.fileExists(atPath: url.path) ? url : nil
  }

  func previewImageData(for item: ClipboardItem) -> Data? {
    if let cached = previewThumbnailCache.object(forKey: item.id as NSString) {
      return cached as Data
    }
    if let url = previewImageURL(for: item), let data = try? Data(contentsOf: url) {
      previewThumbnailCache.setObject(data as NSData, forKey: item.id as NSString)
      return data
    }
    return inMemoryImagePayloads[item.id]?.data
  }

  func bumpTimestamp(for item: ClipboardItem) {
    guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }

    var bumped = items[index]
    bumped.lastCopiedAt = now()
    var updated = items
    updated.remove(at: index)
    updated.insert(bumped, at: 0)
    persistEntryMetadata(bumped)
    replaceItems(with: updated)
  }

  @discardableResult
  func writeToPasteboard(
    _ item: ClipboardItem,
    plainTextOnly: Bool = false,
    pasteboard: NSPasteboard = .general
  ) -> Int? {
    if plainTextOnly {
      guard let plain = fullText(for: item), !plain.isEmpty else { return nil }
      pasteboard.clearContents()
      guard pasteboard.setString(plain, forType: .string) else { return nil }
      return pasteboard.changeCount
    }

    switch item.content {
    case .files(let paths):
      let urls = paths.map { NSURL(fileURLWithPath: $0) }
      guard !urls.isEmpty else { return nil }
      pasteboard.clearContents()
      guard pasteboard.writeObjects(urls) else { return nil }
      return pasteboard.changeCount

    case .text(_, _, let formats):
      guard let text = fullText(for: item), !text.isEmpty else { return nil }
      let pasteboardItem = NSPasteboardItem()
      pasteboardItem.setString(text, forType: .string)
      let formatMap = loadRichFormats(for: item.id, formatTypes: formats)
      for (type, data) in formatMap {
        pasteboardItem.setData(data, forType: NSPasteboard.PasteboardType(type))
      }
      pasteboard.clearContents()
      guard pasteboard.writeObjects([pasteboardItem]) else { return nil }
      return pasteboard.changeCount

    case .image(_, _, _, _, let formatType):
      guard let data = loadImageData(for: item.id, formatType: formatType) else { return nil }
      let pasteboardItem = NSPasteboardItem()
      pasteboardItem.setData(data, forType: NSPasteboard.PasteboardType(formatType))
      pasteboard.clearContents()
      guard pasteboard.writeObjects([pasteboardItem]) else { return nil }
      return pasteboard.changeCount
    }
  }

  private func loadRichFormats(for id: String, formatTypes: [String]) -> [String: Data] {
    if let cached = inMemoryFormatPayloads[id] { return cached }
    guard let directory = entryDirectoryURL(for: id) else { return [:] }

    var loaded = [String: Data]()
    for formatType in formatTypes {
      let url = directory.appendingPathComponent(formatType)
      if let data = try? Data(contentsOf: url) {
        loaded[formatType] = data
      }
    }
    return loaded
  }

  private func loadImageData(for id: String, formatType: String) -> Data? {
    if let cached = inMemoryImagePayloads[id] { return cached.data }
    guard let directory = entryDirectoryURL(for: id) else { return nil }

    return try? Data(contentsOf: directory.appendingPathComponent(formatType))
  }

  private func replaceItems(with newItems: [ClipboardItem]) {
    let cutoff = retention.cutoff(before: now())
    let pinned = newItems.filter(\.isPinned)
    let unpinned = newItems.filter { !$0.isPinned }
    let keptUnpinned = unpinned.filter { item in
      cutoff.map { item.lastCopiedAt >= $0 } ?? true
    }
    let keptIDs = Set(pinned.map(\.id) + keptUnpinned.prefix(Self.maximumItemCount).map(\.id))
    let keptItems = newItems.filter { keptIDs.contains($0.id) }

    let removedIDs = Set(items.map(\.id)).union(newItems.map(\.id)).subtracting(keptIDs)
    for removedID in removedIDs {
      removeEntryFiles(for: removedID)
      inMemoryTextPayloads.removeValue(forKey: removedID)
      inMemoryFormatPayloads.removeValue(forKey: removedID)
      inMemoryImagePayloads.removeValue(forKey: removedID)
      previewThumbnailCache.removeObject(forKey: removedID as NSString)
    }

    guard keptItems != items else { return }

    items = keptItems
  }

  private func loadExistingEntries(legacyFileURL: URL?) {
    if let directoryURL, FileManager.default.fileExists(atPath: directoryURL.path) {
      let entries =
        (try? FileManager.default.contentsOfDirectory(
          at: directoryURL,
          includingPropertiesForKeys: [.isDirectoryKey],
          options: .skipsHiddenFiles
        )) ?? []

      var loaded = [ClipboardItem]()
      for entryURL in entries {
        let metadataURL = entryURL.appendingPathComponent("entry.json")
        guard let data = try? Data(contentsOf: metadataURL),
          let item = try? JSONDecoder().decode(ClipboardItem.self, from: data)
        else { continue }
        loaded.append(item)
      }

      loaded.sort { $0.lastCopiedAt > $1.lastCopiedAt }
      items = loaded
    }

    migrateLegacyFileIfNeeded(legacyFileURL)
  }

  private func migrateLegacyFileIfNeeded(_ legacyFileURL: URL?) {
    guard let legacyFileURL,
      FileManager.default.fileExists(atPath: legacyFileURL.path),
      let data = try? Data(contentsOf: legacyFileURL),
      let legacyItems = try? JSONDecoder().decode([LegacyClipboardItem].self, from: data)
    else { return }

    var existingByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    var allPersisted = true

    for legacy in legacyItems.sorted(by: { $0.lastCopiedAt > $1.lastCopiedAt }) {
      let id = contentHash(for: .text(legacy.text, formats: [:]))
      if existingByID[id] != nil { continue }

      let isLongText = legacy.text.utf8.count > Self.inlineTextPreviewBytes
      let inlineText =
        isLongText
        ? Self.truncatedUTF8(legacy.text, maxBytes: Self.inlineTextPreviewBytes)
        : legacy.text
      let item = ClipboardItem(
        id: id,
        content: .text(value: inlineText, isLongText: isLongText, formats: []),
        source: legacy.source,
        lastCopiedAt: legacy.lastCopiedAt,
        isPinned: false,
        ocrText: ""
      )

      if directoryURL == nil {
        if isLongText { inMemoryTextPayloads[id] = legacy.text }
        existingByID[id] = item
      } else if persistEntry(
        item,
        longText: isLongText ? legacy.text : nil,
        richFormats: [:],
        imageBlob: nil,
        previewPNG: nil
      ) {
        existingByID[id] = item
      } else {
        allPersisted = false
      }
    }

    items = existingByID.values.sorted { $0.lastCopiedAt > $1.lastCopiedAt }

    if directoryURL != nil, allPersisted {
      try? FileManager.default.removeItem(at: legacyFileURL)
    }
  }

  private func entryDirectoryURL(for id: String) -> URL? {
    directoryURL?.appendingPathComponent(id, isDirectory: true)
  }

  @discardableResult
  private func persistEntry(
    _ item: ClipboardItem,
    longText: String?,
    richFormats: [String: Data],
    imageBlob: (type: String, data: Data)?,
    previewPNG: Data?
  ) -> Bool {
    guard let directoryURL, let entryDirectory = entryDirectoryURL(for: item.id) else {
      return false
    }

    let fileManager = FileManager.default
    do {
      try fileManager.createDirectory(
        at: directoryURL,
        withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700]
      )
      try fileManager.createDirectory(
        at: entryDirectory,
        withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700]
      )
    } catch {
      return false
    }

    if let longText {
      guard let textData = longText.data(using: .utf8),
        writePrivateFile(textData, to: entryDirectory.appendingPathComponent("text.txt"))
      else { return false }
    }
    for (type, data) in richFormats {
      guard writePrivateFile(data, to: entryDirectory.appendingPathComponent(type)) else {
        return false
      }
    }
    if let imageBlob {
      guard
        writePrivateFile(imageBlob.data, to: entryDirectory.appendingPathComponent(imageBlob.type))
      else { return false }
    }
    if let previewPNG {
      guard writePrivateFile(previewPNG, to: entryDirectory.appendingPathComponent("preview.png"))
      else { return false }
    }

    return persistEntryMetadata(item)
  }

  @discardableResult
  private func persistEntryMetadata(_ item: ClipboardItem) -> Bool {
    guard let entryDirectory = entryDirectoryURL(for: item.id),
      let data = try? JSONEncoder().encode(item)
    else { return false }

    let fileManager = FileManager.default
    do {
      try fileManager.createDirectory(
        at: entryDirectory,
        withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700]
      )
    } catch {
      return false
    }

    return writePrivateFile(data, to: entryDirectory.appendingPathComponent("entry.json"))
  }

  @discardableResult
  private func writePrivateFile(_ data: Data, to url: URL) -> Bool {
    do {
      try data.write(to: url, options: .atomic)
      try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
      return true
    } catch {
      return false
    }
  }

  private func removeEntryFiles(for id: String) {
    guard let entryDirectory = entryDirectoryURL(for: id),
      FileManager.default.fileExists(atPath: entryDirectory.path)
    else { return }

    try? FileManager.default.removeItem(at: entryDirectory)
  }

  private func contentHash(for payload: CapturedClipboardPayload) -> String {
    var hasher = SHA256()

    switch payload {
    case .text(let value, let formats):
      hasher.update(data: Data("text\0".utf8))
      hasher.update(data: Data(value.utf8))
      for key in formats.keys.sorted() {
        guard let blob = formats[key] else { continue }
        hasher.update(data: Data("\0\(key)\0".utf8))
        hasher.update(data: blob)
      }

    case .image(let formatType, let data):
      hasher.update(data: Data("image\0\(formatType)\0".utf8))
      hasher.update(data: data)

    case .files(let paths):
      hasher.update(data: Data("files\0".utf8))
      hasher.update(data: Data(paths.joined(separator: "\0").utf8))
    }

    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  private static func truncatedUTF8(_ value: String, maxBytes: Int) -> String {
    var result = ""
    var byteCount = 0
    for character in value {
      let characterBytes = character.utf8.count
      if byteCount + characterBytes > maxBytes { break }
      result.append(character)
      byteCount += characterBytes
    }
    return result
  }

  private static func inspectAndThumbnailImage(
    data: Data
  ) -> (width: Int, height: Int, previewPNG: Data)? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int,
      width > 0, height > 0,
      width <= maximumImageDimension, height <= maximumImageDimension
    else { return nil }

    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), previewThumbnailMaxPixelSize),
    ]
    guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }

    let outputData = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        outputData,
        "public.png" as CFString,
        1,
        nil
      )
    else { return nil }

    CGImageDestinationAddImage(destination, thumbnail, nil)
    guard CGImageDestinationFinalize(destination) else { return nil }

    return (width: width, height: height, previewPNG: outputData as Data)
  }
}

private struct LegacyClipboardItem: Decodable {
  let id: UUID
  let text: String
  let source: ClipboardSource?
  let lastCopiedAt: Date
}
