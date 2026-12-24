import Foundation

struct ClipboardSearchIndex {
  private static let searchableLength = 10_000

  private let items: [ClipboardItem]
  private let haystacks: [String]

  init(items: [ClipboardItem]) {
    self.items = items
    haystacks = items.map { item in
      let body: String
      switch item.content {
      case .text(let value, _, _):
        body = String(value.prefix(Self.searchableLength))
      case .image(let name, _, _, _, _):
        body = name
      case .files(let paths):
        body = paths.joined(separator: "\n")
      }

      let combined = [
        item.source?.name ?? "",
        item.kind.title,
        item.ocrText,
        body,
      ].joined(separator: "\n")

      return SearchText.normalized(combined)
    }
  }

  func matches(for query: String, kind: ClipboardItemKind = .all) -> [ClipboardItem] {
    let words = SearchText.normalized(query).split(separator: " ")
    var pinned = [ClipboardItem]()
    var unpinned = [ClipboardItem]()

    for (item, haystack) in zip(items, haystacks) {
      if kind != .all, item.kind != kind { continue }
      if !words.isEmpty, !words.allSatisfy({ haystack.contains($0) }) { continue }

      if item.isPinned {
        pinned.append(item)
      } else {
        unpinned.append(item)
      }
    }

    return pinned + unpinned
  }
}
