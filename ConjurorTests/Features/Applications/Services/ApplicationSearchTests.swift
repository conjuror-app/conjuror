import Foundation
import Testing

@testable import Conjuror

@Suite("Application Search")
struct ApplicationSearchTests {
  @Test("Exact, prefix, token, and substring matches are ordered")
  func testMatchOrder() {
    let applications = [
      application("Decoder", id: "dev.example.viewer"),
      application("Visual Studio Code", id: "dev.example.editor"),
      application("Studio Code", id: "dev.example.token"),
      application("CodeBox", id: "dev.example.prefix"),
      application("Code", id: "dev.example.exact"),
    ]

    let result = SearchIndex(applications).ranked(
      query: "code",
      recency: [:]
    )

    #expect(
      result.map(\.displayName) == [
        "Code", "CodeBox", "Studio Code", "Visual Studio Code", "Decoder",
      ]
    )
  }

  @Test("Acronym matches follow token matches")
  func testAcronymMatchesAfterTokenMatches() {
    let applications = [
      application("Very Special Code", id: "dev.example.acronym"),
      application("My VS Code", id: "dev.example.tokens"),
    ]

    let result = SearchIndex(applications).ranked(
      query: "vs",
      recency: [:]
    )

    #expect(result.map(\.displayName) == ["My VS Code", "Very Special Code"])
  }

  @Test("Compact fuzzy matches rank first")
  func testCompactFuzzyMatchesRankFirst() {
    let applications = [
      application("Xylophone", id: "dev.example.xylophone"),
      application("Xylocardial", id: "dev.example.spread"),
      application("Xcode", id: "com.apple.dt.Xcode"),
    ]

    let result = SearchIndex(applications).ranked(
      query: "xcd",
      recency: [:]
    )

    #expect(result.map(\.displayName) == ["Xcode", "Xylocardial"])
  }

  @Test("Recent successful launches break equal-match ties")
  func testRecencyTies() {
    let older = application("Alpha Editor", id: "dev.example.alpha")
    let newer = application("Atlas Editor", id: "dev.example.atlas")

    let result = SearchIndex([older, newer]).ranked(
      query: "a",
      recency: [
        older.persistenceKey: Date(timeIntervalSince1970: 10),
        newer.persistenceKey: Date(timeIntervalSince1970: 20),
      ]
    )

    #expect(result.map(\.displayName) == ["Atlas Editor", "Alpha Editor"])
  }

  @Test("Names and paths provide stable ordering without recency")
  func testStableOrder() {
    let applications = [
      application("Zulu", id: nil, path: "/Applications/Zulu-B.app"),
      application("Alpha", id: nil, path: "/Applications/Alpha.app"),
      application("Zulu", id: nil, path: "/Applications/Zulu-A.app"),
    ]

    let result = SearchIndex(applications).ranked(
      query: "",
      recency: [:]
    )

    #expect(
      result.map(\.url.path) == [
        "/Applications/Alpha.app",
        "/Applications/Zulu-A.app",
        "/Applications/Zulu-B.app",
      ]
    )
  }

  @Test("Launches rank separate installations independently")
  func testIndependentInstallationRecency() {
    let stable = application("Xcode", id: "com.apple.dt.Xcode", path: "/Applications/Xcode.app")
    let beta = application("Xcode", id: "com.apple.dt.Xcode", path: "/Applications/Xcode-Beta.app")
    let index = SearchIndex([stable, beta])

    #expect(stable != beta)
    #expect(
      index.ranked(query: "xcode", recency: [stable.persistenceKey: Date()]) == [
        stable, beta,
      ]
    )
    #expect(
      index.ranked(query: "xcode", recency: [beta.persistenceKey: Date()]) == [beta, stable]
    )
  }

  @Test(
    "Existing bundle launch history is a fallback for installation history"
  )
  func testLegacyLaunchHistoryFallback() {
    let alpha = application("Alpha", id: "dev.example.Alpha")
    let beta = application("Beta", id: "dev.example.beta")
    let index = SearchIndex([alpha, beta])
    let legacy: [String: Date] = [
      "dev.example.alpha": Date(timeIntervalSince1970: 20),
      beta.persistenceKey: Date(timeIntervalSince1970: 10),
    ]

    #expect(index.ranked(query: "", recency: legacy) == [alpha, beta])
    var updated = legacy
    updated[alpha.persistenceKey] = Date(timeIntervalSince1970: 5)
    #expect(index.ranked(query: "", recency: updated) == [beta, alpha])
  }

  @Test("Symlinks share the identity of their destination")
  func testCanonicalInstallationIdentity() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let target = directory.appendingPathComponent("Editor.app")
    let alias = directory.appendingPathComponent("Alias.app")
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: target)
    let original = application("Editor", id: "dev.example.editor", path: target.path)
    let linked = application("Editor", id: "dev.example.editor", path: alias.path)

    #expect(original.id == linked.id)
    #expect(original == linked)
    #expect(Set([original, linked]).count == 1)
  }

  @Test("An exact alias ranks its app above exact names and recent launches")
  func testExactAliasRanksFirst() {
    let visualStudioCode = application("Visual Studio Code", id: "com.microsoft.VSCode")
    let exactName = application("VS", id: "dev.example.vs")
    let recentToken = application("My VS Tool", id: "dev.example.token")

    let result = SearchIndex(
      [exactName, recentToken, visualStudioCode],
      aliases: [visualStudioCode.persistenceKey: "VS"]
    ).ranked(
      query: "vs",
      recency: [recentToken.persistenceKey: Date(), exactName.persistenceKey: Date()]
    )

    #expect(result.first == visualStudioCode)
    #expect(result.dropFirst().first == exactName)
  }

  @Test("A partial alias ranks as a name prefix, ordered by recency")
  func testPartialAliasMatchesAsPrefix() {
    let terminal = application("Terminal", id: "com.apple.Terminal")
    let safari = application("Safari", id: "com.apple.Safari")
    let exactName = application("S", id: "dev.example.s")
    let substring = application("Notes", id: "com.apple.Notes")
    let applications = [substring, terminal, safari, exactName]
    let aliases = [terminal.persistenceKey: "sh"]

    let withoutRecency = SearchIndex(applications, aliases: aliases)
      .ranked(query: "s", recency: [:])
    let withRecency = SearchIndex(applications, aliases: aliases)
      .ranked(query: "s", recency: [terminal.persistenceKey: Date()])

    #expect(withoutRecency.map(\.displayName) == ["S", "Safari", "Terminal", "Notes"])
    #expect(withRecency.map(\.displayName) == ["S", "Terminal", "Safari", "Notes"])
    #expect(!SearchIndex(applications).ranked(query: "s", recency: [:]).contains(terminal))
  }

  @Test("Aliases match regardless of case and diacritics")
  func testAliasNormalization() {
    let terminal = application("Terminal", id: "com.apple.Terminal")
    let other = application("Térm Notes", id: "dev.example.notes")

    let result = SearchIndex([other, terminal], aliases: [terminal.persistenceKey: "Tërm"])
      .ranked(query: "TERM", recency: [:])

    #expect(result.first == terminal)
  }

  @Test("Learned query memory promotes a chosen match above prefix and recency ties")
  func testLearnedQueryMemory() {
    let safari = application("Safari", id: "com.apple.Safari")
    let slack = application("Slack", id: "com.tinyspeck.slackmacgap")
    let exactS = application("S", id: "dev.example.s")
    let index = SearchIndex([safari, slack, exactS])

    let withoutExact = SearchIndex([safari, slack]).ranked(
      query: "s",
      recency: [safari.persistenceKey: Date(timeIntervalSince1970: 100)],
      learnedKey: slack.persistenceKey
    )
    #expect(withoutExact.map(\.displayName) == ["Slack", "Safari"])

    let withExact = index.ranked(
      query: "s",
      recency: [:],
      learnedKey: slack.persistenceKey
    )
    #expect(withExact.map(\.displayName) == ["S", "Slack", "Safari"])
  }

  @Test("DP fuzzy scoring prefers camelCase and word boundary matches")
  func testDPFuzzyScoringPrefersBoundaries() {
    let camel = application("GitHubDesktop", id: "dev.example.camel")
    let scattered = application("GazingIntoTheHeartOfDarkness", id: "dev.example.scattered")

    let result = SearchIndex([scattered, camel]).ranked(query: "ghd", recency: [:])
    #expect(result.first == camel)
  }

}
