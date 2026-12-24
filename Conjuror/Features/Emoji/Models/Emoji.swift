import Foundation

struct Emoji: Identifiable, Hashable, Sendable {
  static let catalog: [Emoji] = {
    let url = Bundle.main.url(forResource: "EmojiCatalog", withExtension: "data")!
    let compressed = try! Data(contentsOf: url) as NSData
    let data = try! compressed.decompressed(using: .zlib) as Data
    let raw = String(decoding: data, as: UTF8.self)

    return raw.split(separator: "\n").compactMap { line -> Emoji? in
      let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)

      guard fields.count == 3 else { return nil }

      return Emoji(
        value: String(fields[0]),
        name: String(fields[1]),
        keywords: fields[2].split(separator: ",").map(String.init)
      )
    }
  }()

  static let byValue = Dictionary(uniqueKeysWithValues: catalog.map { ($0.value, $0) })

  private static let skinToneVariants = Dictionary(
    uniqueKeysWithValues: catalog.compactMap { emoji -> (String, Emoji)? in
      guard emoji.skinTones.count == 1, let modifierName = emoji.skinTones.first else {
        return nil
      }

      return (skinToneKey(baseName: emoji.baseName, modifierName: modifierName), emoji)
    }
  )

  static func withPreferredSkinTone(_ emoji: [Emoji], _ skinTone: EmojiSkinTone) -> [Emoji] {
    emoji.compactMap { emoji in
      guard !emoji.hasSkinTone else { return nil }

      guard let modifierName = skinTone.modifierName else { return emoji }

      return skinToneVariants[skinToneKey(baseName: emoji.name, modifierName: modifierName)]
        ?? emoji
    }
  }

  static func skinToneCycle(for emoji: Emoji) -> [Emoji] {
    guard let base = byBaseName[emoji.baseName] else { return [] }
    let variants = EmojiSkinTone.modifierNames.compactMap {
      skinToneVariants[skinToneKey(baseName: base.name, modifierName: $0)]
    }
    guard !variants.isEmpty else { return [] }
    return [base] + variants
  }

  static func nextSkinTone(for emoji: Emoji) -> Emoji? {
    let cycle = skinToneCycle(for: emoji)
    guard !cycle.isEmpty else { return nil }
    guard let index = cycle.firstIndex(of: emoji) else { return cycle.first }
    return cycle[(index + 1) % cycle.count]
  }

  private static let byBaseName = Dictionary(
    catalog.filter { !$0.hasSkinTone }.map { ($0.name, $0) },
    uniquingKeysWith: { first, _ in first }
  )

  private static func skinToneKey(baseName: String, modifierName: String) -> String {
    "\(baseName)\0\(modifierName)"
  }

  let value: String
  let name: String
  let keywords: [String]

  var id: String { value }

  var supportsSkinToneCycling: Bool {
    !Self.skinToneCycle(for: self).isEmpty
  }

  var baseName: String {
    guard let separator = name.range(of: ": ") else { return name }

    let descriptors = descriptors(after: separator)
    let baseDescriptors = descriptors.filter { !EmojiSkinTone.modifierNames.contains($0) }

    guard baseDescriptors.count != descriptors.count else { return name }

    let prefix = name[..<separator.lowerBound]

    return baseDescriptors.isEmpty
      ? String(prefix)
      : "\(prefix): \(baseDescriptors.joined(separator: ", "))"
  }

  var hasSkinTone: Bool { !skinTones.isEmpty }

  var skinTones: [String] {
    guard let separator = name.range(of: ": ") else { return [] }

    return descriptors(after: separator).filter(EmojiSkinTone.modifierNames.contains)
  }

  private func descriptors(after separator: Range<String.Index>) -> [String] {
    name[separator.upperBound...]
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespaces) }
  }
}

enum EmojiSkinTone: String, CaseIterable, Identifiable, Sendable {
  case `default`
  case light
  case mediumLight
  case medium
  case mediumDark
  case dark

  static let modifierNames = allCases.compactMap(\.modifierName)

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .default: "Default"
    case .light: "Light"
    case .mediumLight: "Medium-Light"
    case .medium: "Medium"
    case .mediumDark: "Medium-Dark"
    case .dark: "Dark"
    }
  }

  var exampleEmoji: String {
    switch self {
    case .default: "👋"
    case .light: "👋🏻"
    case .mediumLight: "👋🏼"
    case .medium: "👋🏽"
    case .mediumDark: "👋🏾"
    case .dark: "👋🏿"
    }
  }

  var modifierName: String? {
    switch self {
    case .default: nil
    case .light: "light skin tone"
    case .mediumLight: "medium-light skin tone"
    case .medium: "medium skin tone"
    case .mediumDark: "medium-dark skin tone"
    case .dark: "dark skin tone"
    }
  }
}
