import Foundation

struct EmojiRanker {
  struct Index {
    private let emoji: [Emoji]
    private let byValue: [String: Emoji]
    private let searchableEmoji: [SearchableEmoji]

    init(emoji: [Emoji]) {
      self.emoji = emoji
      byValue = Dictionary(emoji.map { ($0.value, $0) }, uniquingKeysWith: { first, _ in first })
      searchableEmoji = emoji.enumerated().map { index, emoji in
        let normalizedName = EmojiRanker.normalized(emoji.name)
        let normalizedKeywords = emoji.keywords.map(EmojiRanker.normalized)

        return SearchableEmoji(
          emojiIndex: index,
          normalizedName: normalizedName,
          searchableText: ([normalizedName] + normalizedKeywords).joined(separator: " "),
          tokens: ([normalizedName] + normalizedKeywords).flatMap(SearchText.tokens)
        )
      }
    }

    func ranked(query: String) -> [Emoji] {
      let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
      if let exactGlyph = byValue[trimmed] {
        return [exactGlyph]
      }

      let stripped = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
      let query = EmojiRanker.normalized(stripped)

      guard !query.isEmpty else {
        return trimmed.isEmpty ? emoji : []
      }

      let queryTokens = SearchText.tokens(in: query)

      return searchableEmoji.compactMap { candidate -> (Int, Int)? in
        let score: Int

        if candidate.normalizedName == query {
          score = 0
        } else if candidate.normalizedName.hasPrefix(query) {
          score = 1
        } else if !queryTokens.isEmpty,
          queryTokens.allSatisfy({ queryToken in
            candidate.tokens.contains(where: { $0.hasPrefix(queryToken) })
          })
        {
          score = 2
        } else if candidate.searchableText.contains(query) {
          score = 3
        } else {
          return nil
        }

        return (candidate.emojiIndex, score)
      }
      .sorted {
        $0.1 == $1.1 ? emoji[$0.0].name < emoji[$1.0].name : $0.1 < $1.1
      }
      .map { emoji[$0.0] }
    }
  }

  static func isExactEmojiGlyph(_ query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return !trimmed.isEmpty && Emoji.byValue[trimmed] != nil
  }

  static func requestsSkinTone(_ query: String) -> Bool {
    let query = normalized(query)

    return query.contains("skin tone") || query.contains("light")
      || query.contains("medium") || query.contains("dark")
  }

  private static func normalized(_ value: String) -> String {
    SearchText.normalized(
      value
        .replacingOccurrences(of: "_", with: " ")
        .replacingOccurrences(of: "-", with: " ")
    )
  }
}

private struct SearchableEmoji {
  let emojiIndex: Int
  let normalizedName: String
  let searchableText: String
  let tokens: [String]
}
