import Testing

@testable import Conjuror

@Suite("Emoji Ranker")
struct EmojiRankerTests {
  @Test("Symbol queries do not match unrelated emoji", arguments: ["???", "😀"])
  func testSymbolQueries(query: String) {
    let index = EmojiRanker.Index(emoji: [Emoji(value: "🐕", name: "dog", keywords: [])])
    #expect(index.ranked(query: query).isEmpty)
  }

  @Test("Recognizes explicit skin-tone searches")
  func testRecognizesExplicitSkinToneQueries() {
    #expect(EmojiRanker.requestsSkinTone("medium-dark skin tone"))
    #expect(!EmojiRanker.requestsSkinTone("waving hand"))
  }

  @Test("Emoji ranking: CLDR keywords match emoji")
  func testCLDRKeywordsMatchEmoji() throws {
    let emoji = try #require(Emoji.catalog.first { $0.value == "😂" })

    #expect(emoji.keywords.contains("lol"))
    #expect(EmojiRanker.Index(emoji: [emoji]).ranked(query: "lol") == [emoji])
  }

  @Test("Emoji ranking: Unicode names rank before keyword matches")
  func testNamesRankBeforeKeywords() {
    let namedMatch = Emoji(
      value: "🐕",
      name: "dog",
      keywords: []
    )
    let keywordMatch = Emoji(
      value: "🐶",
      name: "puppy face",
      keywords: ["dog"]
    )

    let result = EmojiRanker.Index(emoji: [keywordMatch, namedMatch]).ranked(query: "dog")

    #expect(result == [namedMatch, keywordMatch])
  }
}
