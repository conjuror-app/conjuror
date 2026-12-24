import Foundation

enum ClipboardItemKind: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
  case all
  case text
  case images
  case files
  case links
  case emails
  case colors

  var id: String { rawValue }

  var title: String {
    switch self {
    case .all: "All types"
    case .text: "Text"
    case .images: "Images"
    case .files: "Files"
    case .links: "Links"
    case .emails: "Emails"
    case .colors: "Colors"
    }
  }

  var next: Self {
    let cases = Self.allCases
    guard let index = cases.firstIndex(of: self) else { return .all }
    return cases[(index + 1) % cases.count]
  }
}

struct ClipboardColor: Equatable, Hashable, Sendable {
  let red: UInt8
  let green: UInt8
  let blue: UInt8

  static func parse(_ value: String) -> Self? {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasPrefix("#"), trimmed.count == 4 || trimmed.count == 7 else { return nil }

    let hex = trimmed.dropFirst()
    var values = [UInt8]()

    for scalar in hex.unicodeScalars {
      guard let digit = hexDigit(scalar.value) else { return nil }
      values.append(digit)
    }

    if values.count == 3 {
      return Self(red: values[0] * 17, green: values[1] * 17, blue: values[2] * 17)
    }

    return Self(
      red: values[0] * 16 + values[1],
      green: values[2] * 16 + values[3],
      blue: values[4] * 16 + values[5]
    )
  }

  private static func hexDigit(_ scalar: UInt32) -> UInt8? {
    switch scalar {
    case 0x30...0x39: UInt8(scalar - 0x30)
    case 0x41...0x46: UInt8(scalar - 0x41 + 10)
    case 0x61...0x66: UInt8(scalar - 0x61 + 10)
    default: nil
    }
  }

  var rgbDescription: String {
    "RGB · \(red) · \(green) · \(blue)"
  }
}

enum ClipboardContent: Codable, Equatable, Hashable, Sendable {
  case text(value: String, isLongText: Bool = false, formats: [String] = [])
  case image(name: String, width: Int, height: Int, byteCount: Int, formatType: String)
  case files(paths: [String])

  var kind: ClipboardItemKind {
    switch self {
    case .files:
      return .files
    case .image:
      return .images
    case .text(let value, _, _):
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.contains(where: \.isWhitespace) { return .text }
      if ClipboardColor.parse(trimmed) != nil { return .colors }
      if trimmed.hasPrefix("https://") || trimmed.hasPrefix("http://") { return .links }
      let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
      if parts.count == 2, !parts[0].isEmpty, parts[1].contains(".") { return .emails }
      return .text
    }
  }
}

struct ClipboardItem: Codable, Equatable, Identifiable, Sendable {
  private static let previewLength = 300

  let id: String
  let content: ClipboardContent
  let source: ClipboardSource?
  var lastCopiedAt: Date
  var isPinned: Bool
  var ocrText: String

  init(
    id: String = UUID().uuidString,
    content: ClipboardContent,
    source: ClipboardSource? = nil,
    lastCopiedAt: Date = Date(),
    isPinned: Bool = false,
    ocrText: String = ""
  ) {
    self.id = id
    self.content = content
    self.source = source
    self.lastCopiedAt = lastCopiedAt
    self.isPinned = isPinned
    self.ocrText = ocrText
  }

  init(
    id: String = UUID().uuidString,
    text: String,
    source: ClipboardSource? = nil,
    lastCopiedAt: Date = Date(),
    isPinned: Bool = false
  ) {
    self.init(
      id: id,
      content: .text(value: text),
      source: source,
      lastCopiedAt: lastCopiedAt,
      isPinned: isPinned,
      ocrText: ""
    )
  }

  var kind: ClipboardItemKind { content.kind }

  var text: String {
    switch content {
    case .text(let value, _, _): value
    case .image: ocrText
    case .files(let paths): paths.joined(separator: "\n")
    }
  }

  var color: ClipboardColor? {
    guard case .text(let value, _, _) = content else { return nil }
    return ClipboardColor.parse(value)
  }

  var hasRichTextFormats: Bool {
    guard case .text(_, _, let formats) = content else { return false }
    return !formats.isEmpty
  }

  var canCopyPlainText: Bool {
    switch content {
    case .text: true
    case .image: !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    case .files: false
    }
  }

  var preview: String {
    switch content {
    case .text(let value, _, _):
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      let display = trimmed.hasPrefix("https://") ? String(trimmed.dropFirst(8)) : trimmed
      return String(
        display.prefix(Self.previewLength * 2)
          .split(whereSeparator: \.isWhitespace)
          .joined(separator: " ")
          .prefix(Self.previewLength)
      )
    case .image(let name, _, _, _, _):
      return name
    case .files(let paths):
      if paths.count == 1, let first = paths.first {
        return URL(fileURLWithPath: first).lastPathComponent
      }
      return "\(paths.count) files"
    }
  }

  var compactAgeDescription: String {
    Self.compactAge(from: lastCopiedAt, to: Date())
  }

  static func compactAge(from date: Date, to now: Date) -> String {
    let elapsed = max(0, Int(now.timeIntervalSince(date)))
    if elapsed < 60 { return "Now" }
    if elapsed < 3_600 { return "\(elapsed / 60)m" }
    if elapsed < 86_400 { return "\(elapsed / 3_600)h" }
    return "\(elapsed / 86_400)d"
  }

  static func formattedByteCount(_ byteCount: Int) -> String {
    if byteCount < 1_000 { return "\(byteCount) B" }
    let unit = byteCount < 1_000_000 ? 1_000 : 1_000_000
    let tenths = (byteCount * 10 + unit / 2) / unit
    let suffix = unit == 1_000 ? "KB" : "MB"
    return "\(tenths / 10).\(tenths % 10) \(suffix)"
  }
}

struct ClipboardSource: Codable, Equatable, Hashable, Sendable {
  let name: String?
  let bundleIdentifier: String?
  var bundlePath: String?

  init(name: String?, bundleIdentifier: String?, bundlePath: String? = nil) {
    self.name = name
    self.bundleIdentifier = bundleIdentifier
    self.bundlePath = bundlePath
  }
}

enum CapturedClipboardPayload: Equatable, Sendable {
  case text(String, formats: [String: Data] = [:])
  case image(formatType: String, data: Data)
  case files([String])
}
