import Foundation
import Testing

@testable import Conjuror

@Suite("File Search Service")
struct FileSearchServiceTests {
  @MainActor
  @Test("Unavailable query reports an error")
  func testUnavailableSpotlight() async {
    let metadataQuery = MetadataQueryStub()
    metadataQuery.startResult = false
    let operation = SpotlightSearchOperation(
      query: "notes",
      limit: 200,
      candidateLimit: 1_000,
      gatheringDeadline: .seconds(1),
      metadataQuery: metadataQuery
    )

    do {
      _ = try await operation.results()
      Issue.record("Expected unavailable Spotlight error")
    } catch let error as SpotlightFileSearchError {
      #expect(error == .unavailable)
    } catch {
      Issue.record("Unexpected error: \(error)")
    }

    #expect(metadataQuery.didStop)
  }

  @MainActor
  @Test("Gathering stops at the candidate limit")
  func testCandidateLimit() async throws {
    let metadataQuery = MetadataQueryStub()
    let operation = SpotlightSearchOperation(
      query: "notes",
      limit: 200,
      candidateLimit: 1,
      gatheringDeadline: .seconds(1),
      metadataQuery: metadataQuery
    )
    let resultsTask = Task { try await operation.results() }

    await waitUntil { metadataQuery.didStart }

    metadataQuery.stubResultCount = 1
    NotificationCenter.default.post(
      name: .NSMetadataQueryGatheringProgress,
      object: metadataQuery
    )
    let results = try await resultsTask.value

    #expect(results.isEmpty)
    #expect(metadataQuery.didDisableUpdates)
    #expect(metadataQuery.didStop)
  }

  @MainActor
  @Test("Completion and deadline both return the best available matches", arguments: [false, true])
  func testPartialResults(atDeadline: Bool) async throws {
    let metadata = MetadataQueryStub()
    metadata.items = ["Notes Archive.txt", "Notes", "Notes 2.txt"].map(MetadataItemStub.init)
    let operation = SpotlightSearchOperation(
      query: "notes",
      limit: 1,
      candidateLimit: 10,
      gatheringDeadline: atDeadline ? .milliseconds(10) : .seconds(5),
      metadataQuery: metadata
    )
    let task = Task { try await operation.results() }
    if !atDeadline {
      await waitUntil { metadata.didStart }
      NotificationCenter.default.post(name: .NSMetadataQueryDidFinishGathering, object: metadata)
      operation.cancel()
    }
    let results = try await task.value
    #expect(results.map(\.displayName) == ["Notes"])
    #expect(metadata.didStop)
  }

  @MainActor
  @Test("Stalled query reports a timeout")
  func testStalledSpotlightQueryReportsTimeout() async {
    let metadataQuery = MetadataQueryStub()
    let operation = SpotlightSearchOperation(
      query: "notes",
      limit: 200,
      candidateLimit: 1_000,
      gatheringDeadline: .milliseconds(10),
      metadataQuery: metadataQuery
    )

    do {
      _ = try await operation.results()
      Issue.record("Expected Spotlight timeout error")
    } catch let error as SpotlightFileSearchError {
      #expect(error == .timedOut)
    } catch {
      Issue.record("Unexpected error: \(error)")
    }

    #expect(metadataQuery.didStop)
  }

  @Test("Each word matches its letters in order, ignoring case and diacritics")
  func testFuzzyWords() {
    #expect(matches("xcd", "Xcode.app"))
    #expect(!matches("xcd", "dcx.txt"))
    #expect(matches("rés umé", "Resume.pdf"))
    #expect(matches("char games", "Characteristics of Games.pdf"))
    #expect(!matches("char games", "Characteristics.pdf"))
  }

  @Test("Wildcard characters match literally")
  func testWildcardsMatchLiterally() {
    #expect(matches("*", "a*b.txt"))
    #expect(!matches("*", "notes.txt"))
    #expect(matches("?", "why?.txt"))
    #expect(!matches("?", "notes.txt"))
    #expect(matches("\\", "back\\slash.txt"))
    #expect(!matches("\\", "notes.txt"))
  }

  @Test("Files that don't match the query stay after matches")
  func testUnmatchedFilesFollowMatches() {
    let results = [result("Xylophone"), result("Xcode")]

    let ranked = FileResultRanker.ranked(results: results, query: "xcd")

    #expect(ranked.map(\.displayName) == ["Xcode", "Xylophone"])
  }

  @Test("Existing directory tie-break is preserved")
  func testDirectoryTieBreakIsPreserved() {
    let results = [
      result("Alpha file", isDirectory: false), result("Alpha folder", isDirectory: true),
    ]

    let ranked = FileResultRanker.ranked(results: results, query: "alpha")

    #expect(ranked.map(\.isDirectory) == [true, false])
  }

  private func matches(_ query: String, _ filename: String) -> Bool {
    SpotlightFilenameQuery.predicate(for: query)
      .evaluate(with: [NSMetadataItemDisplayNameKey: filename])
  }

  private func result(_ name: String, isDirectory: Bool = false) -> FileSearchResult {
    FileSearchResult(
      url: URL(fileURLWithPath: "/tmp/\(name)"),
      displayName: name,
      isDirectory: isDirectory,
      modificationDate: nil
    )
  }
}

private final class MetadataQueryStub: NSMetadataQuery {
  var startResult = true
  var items = [MetadataItemStub]()
  var stubResultCount = 0
  private(set) var didDisableUpdates = false
  private(set) var didStart = false
  private(set) var didStop = false

  override var resultCount: Int {
    max(items.count, stubResultCount)
  }

  override func start() -> Bool {
    didStart = true

    return startResult
  }

  override func stop() {
    didStop = true
  }

  override func disableUpdates() {
    didDisableUpdates = true
  }

  override func result(at index: Int) -> Any {
    items.isEmpty ? NSObject() : items[index]
  }
}

private final class MetadataItemStub: NSMetadataItem {
  let name: String

  init(name: String) {
    self.name = name
    super.init()
  }

  override func value(forAttribute key: String) -> Any? {
    key == NSMetadataItemPathKey ? "/tmp/\(name)" : nil
  }
}
