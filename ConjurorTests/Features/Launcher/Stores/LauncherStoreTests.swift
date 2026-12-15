import AppKit
import Testing

@testable import Conjuror

@MainActor
@Suite("Launcher Store")
struct LauncherStoreTests {
  @Test("A prefix switches from another mode, and semicolon returns to applications")
  func testModePrefixesSwitchBetweenModes() {
    let store = makeStore()

    store.updateQuery(":")
    #expect(store.mode == .emoji)

    store.updateQuery("@safari")
    #expect(store.mode == .running)

    store.updateQuery(";conjuror")
    #expect(store.mode == .applications)
    #expect(store.query == "conjuror")
  }

  @Test("Slash searches files and Command-Return reveals the selected result")
  func testSearchAndRevealSelectedFile() async {
    let result = FileSearchResult(
      url: URL(fileURLWithPath: "/Users/example/Documents/Notes.txt"),
      displayName: "Notes.txt",
      isDirectory: false,
      modificationDate: nil
    )
    var revealedURLs = [URL]()
    let store = makeStore(
      revealInFinder: { revealedURLs.append($0) },
      fileSearcher: FileSearcherStub(results: [result])
    )
    store.updateQuery("/notes")

    while store.isSearchingFiles {
      try? await Task.sleep(for: .milliseconds(10))
    }

    #expect(store.mode == .files)
    #expect(store.query == "notes")
    #expect(store.fileResults == [result])
    #expect(store.selectedResultID == .file(result.id))

    store.revealSelectedResult()

    #expect(revealedURLs == [result.url])
    #expect(store.query.isEmpty)
  }

  @Test("File search waits for two characters")
  func testFileSearchWaitsForTwoCharacters() async {
    let fileSearcher = RecordingFileSearcher()
    let store = makeStore(fileSearcher: fileSearcher)

    store.updateQuery("/n")
    await Task.yield()

    #expect(store.mode == .files)
    #expect(!store.isSearchingFiles)
    #expect(fileSearcher.queries.isEmpty)

    store.updateQuery("no")

    while store.isSearchingFiles {
      try? await Task.sleep(for: .milliseconds(10))
    }

    #expect(fileSearcher.queries == ["no"])
  }

  @Test(
    "A turned-off mode is skipped by its prefix, Tab, and activation",
    arguments: [
      LauncherMode.shortcuts, .emoji, .clipboard, .files, .running, .systemCommands, .chat,
    ]
  )
  func testDisabledModeIsSkipped(mode: LauncherMode) {
    let settings = settingsWithEveryMode()
    setMode(mode, enabled: false, in: settings)
    let store = makeStore(settingsStore: settings)
    let query = "\(prefix(for: mode))text"

    store.updateQuery(query)
    #expect(store.mode == .applications)
    #expect(store.query == query)

    store.updateQuery("")
    for _ in 0..<LauncherMode.allCases.count {
      store.cycleMode()
      #expect(store.mode != mode)
    }

    store.prepareForActivation(mode: mode)
    #expect(store.mode == .applications)
  }

  @Test(
    "Turning an open mode off returns to applications",
    arguments: [LauncherMode.shortcuts, .emoji, .clipboard, .running, .systemCommands, .chat]
  )
  func testDisablingOpenModeLeavesIt(mode: LauncherMode) {
    let settings = settingsWithEveryMode()
    let store = makeStore(settingsStore: settings)
    store.updateQuery(prefix(for: mode))
    #expect(store.mode == mode)

    setMode(mode, enabled: false, in: settings)

    #expect(store.mode == .applications)
  }

  @Test("Tab mode cycling visits every mode and returns to applications")
  func testModeCycle() {
    let store = makeStore()

    store.cycleMode()
    #expect(store.mode == .shortcuts)

    store.cycleMode()
    #expect(store.mode == .emoji)

    store.cycleMode()
    #expect(store.mode == .files)

    store.cycleMode()
    #expect(store.mode == .running)

    store.cycleMode()
    #expect(store.mode == .systemCommands)

    store.cycleMode()
    #expect(store.mode == .chat)

    store.cycleMode()
    #expect(store.mode == .applications)

    store.cycleMode(backwards: true)
    #expect(store.mode == .chat)

    store.cycleMode(backwards: true)
    #expect(store.mode == .systemCommands)

    store.cycleMode(backwards: true)
    #expect(store.mode == .running)

    store.cycleMode(backwards: true)
    #expect(store.mode == .files)

    store.cycleMode(backwards: true)
    #expect(store.mode == .emoji)

    store.cycleMode(backwards: true)
    #expect(store.mode == .shortcuts)

    store.cycleMode(backwards: true)
    #expect(store.mode == .applications)
  }

  @Test("Calculator does not evaluate in shortcuts mode")
  func testNoCalculatorInShortcuts() {
    let store = makeStore()

    store.updateQuery(">2 + 3")

    #expect(store.mode == .shortcuts)
    #expect(store.calculatorResult == nil)
    #expect(!store.isCalculatorSelected)
  }

  @Test("Currency updates preserve selection and refresh the current conversion")
  func testCurrencyRateUpdates() async {
    let first = shortcut("Alpha", id: "alpha")
    let second = shortcut("Beta", id: "beta")
    let store = makeStore(shortcuts: [first, second])
    let rates = CurrencyRates(
      base: "USD",
      rates: ["EUR": 0.8],
      fetchedAt: Date()
    )

    store.prepareForActivation(mode: .shortcuts)
    await waitForShortcuts(store)
    store.moveSelection(.down)
    store.setCurrencyRates(rates)
    #expect(store.selectedResultID == .shortcut(second.id))

    store.updateQuery(";100 USD to EUR")
    #expect(store.calculatorResult?.copyText == "80.00 EUR")
    #expect(store.selectedResultID == .calculator)

    store.setCurrencyRates(nil)
    #expect(store.calculatorResult == nil)
    #expect(store.selectedResultID == .webSearch)

    store.setCurrencyRates(rates)
    #expect(store.selectedResultID == .calculator)
    store.moveSelection(.down)
    let updatedRates = CurrencyRates(
      base: "USD",
      rates: ["EUR": 0.9],
      fetchedAt: Date()
    )
    store.setCurrencyRates(updatedRates)
    #expect(store.calculatorResult?.copyText == "90.00 EUR")
    #expect(store.selectedResultID == .webSearch)
  }

  @Test("Load requests share one follow-up refresh", arguments: [false, true])
  func testQueuedReload(cancelFirst: Bool) async {
    let firstApplications = [application("Alpha", id: "dev.example.alpha")]
    let refreshedApplications = [application("Beta", id: "dev.example.beta")]
    let catalog = ControlledCatalog()
    let store = makeStore(
      catalog: catalog,
    )

    store.loadApplications()
    await catalog.waitForLoadCount(1)

    store.loadApplications()
    store.loadApplications()

    if cancelFirst {
      catalog.cancelNext()
    } else {
      catalog.resumeNext(returning: firstApplications)
    }

    await catalog.waitForLoadCount(2)

    #expect(store.isLoading)
    catalog.resumeNext(returning: refreshedApplications)

    while store.isLoading {
      await Task.yield()
    }

    let loadCount = catalog.loadCount
    #expect(loadCount == 2)
    #expect(store.applications == refreshedApplications)
    #expect(store.selectedResultID == .application(refreshedApplications[0].id))
  }

  @Test("Calculator results are pinned before matching applications")
  func testCalculatorSelection() async {
    let application = application("Pine", id: "dev.example.pine")
    let store = makeStore(
      applications: [application],
    )
    store.loadApplications()
    await waitForApplications(store)

    store.query = "pi"

    #expect(store.calculatorResult?.expression == "pi")
    #expect(store.isCalculatorSelected)
    #expect(store.selectedResultID == .calculator)
    #expect(store.filteredApplications.first == application)

    store.moveSelection(.down)
    #expect(!store.isCalculatorSelected)
    #expect(store.selectedResultID == .application(application.id))

    store.moveSelection(.up)
    #expect(store.isCalculatorSelected)
  }

  @Test("Turning the calculator off removes its result from open results")
  func testCalculatorOff() async {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    let application = application("Pine", id: "dev.example.pine")
    let store = makeStore(applications: [application], settingsStore: settings)
    store.loadApplications()
    await waitForApplications(store)
    store.query = "pi"
    #expect(store.isCalculatorSelected)

    settings.setShowsCalculatorResults(false)

    #expect(store.calculatorResult == nil)
    #expect(store.selectedResultID == .application(application.id))

    store.setCurrencyRates(CurrencyRates(base: "EUR", rates: ["USD": 1.1], fetchedAt: .now))
    #expect(store.calculatorResult == nil)
  }

  @Test("Arrow navigation moves selection down and up")
  func testArrowSelection() async {
    let applications = [
      application("Alpha", id: "dev.example.alpha"),
      application("Beta", id: "dev.example.beta"),
      application("Gamma", id: "dev.example.gamma"),
    ]
    let store = makeStore(
      applications: applications,
    )

    store.loadApplications()
    await waitForApplications(store)

    #expect(store.selectedResultID == .application(applications[0].id))

    let scrollRequestAfterLoad = store.selectionScrollRequest
    store.select(.application(applications[1].id))
    #expect(store.selectionScrollRequest == scrollRequestAfterLoad)
    store.select(.application(applications[0].id))

    store.moveSelection(.down)
    #expect(store.selectionScrollRequest != scrollRequestAfterLoad)
    #expect(store.selectedResultID == .application(applications[1].id))

    store.moveSelection(.up)
    #expect(store.selectedResultID == .application(applications[0].id))
  }

  @Test("Launcher store: Return copies calculator results, clears the query, and requests hiding")
  func testCopyCalculation() {
    let clipboard = RecordingClipboard()
    var didRequestHide = false
    let store = makeStore(
      writeToClipboard: clipboard.write,
      onEvent: { if $0 == .calculatorResultCopied { didRequestHide = true } }
    )
    store.query = "2 + 3"

    store.openSelectedResult()

    #expect(clipboard.text == "5")
    #expect(didRequestHide)
    #expect(store.query == "")
    #expect(store.calculatorResult == nil)
  }

  private func settingsWithEveryMode() -> SettingsStore {
    let settings = SettingsStore(userDefaults: makeTestUserDefaults())
    settings.setClipboardHistoryEnabled(true)

    return settings
  }

  private func setMode(_ mode: LauncherMode, enabled: Bool, in settings: SettingsStore) {
    switch mode {
    case .chat: settings.setChatModeEnabled(enabled)
    case .clipboard: settings.setClipboardHistoryEnabled(enabled)
    case .emoji: settings.setEmojiModeEnabled(enabled)
    case .files: settings.setFilesModuleEnabled(enabled)
    case .shortcuts: settings.setShortcutsModeEnabled(enabled)
    case .running: settings.setRunningModeEnabled(enabled)
    case .systemCommands: settings.setSystemCommandsModeEnabled(enabled)
    case .applications: break
    }
  }

  private func prefix(for mode: LauncherMode) -> String {
    ["?", "!", ":", "#", "/", ";", ">", "@"].first {
      LauncherMode.requested(byPrefix: Character($0)) == mode
    }!
  }

  func makeStore(
    applications: [InstalledApplication] = [],
    shortcuts: [AppleShortcut] = [],
    settingsStore: SettingsStore? = nil,
    catalog: ApplicationCatalogLoading? = nil,
    calculator: CalculatorEngine = CalculatorEngine(),
    writeToClipboard: @escaping @MainActor (String) -> Void = Pasteboard.write,
    launchApplication: @escaping @MainActor (InstalledApplication) async throws -> Void =
      LauncherStub().open,
    launchHistory: RecencyStore? = nil,
    shortcutCatalog: ShortcutCatalogLoading? = nil,
    runShortcut: @escaping @MainActor (AppleShortcut) async throws -> Void =
      ShortcutRunnerStub().run,
    shortcutRunHistory: RecencyStore? = nil,
    performSystemCommand: @escaping @MainActor (SystemCommand) async throws -> Void = { _ in },
    emojiHistory: EmojiHistoryStore? = nil,
    revealInFinder: @escaping @MainActor (URL) -> Void = { _ in },
    fileSearcher: FileSearching = FileSearcherStub(results: []),
    runningApplicationController: RunningApplicationControlling? = nil,
    openQuicklink: @escaping @MainActor (URL, Quicklink.Target) async throws -> Void = { _, _ in },
    quicklinkHistory: RecencyStore? = nil,
    clipboardHistory: ClipboardHistoryStore? = nil,
    clipboardPaster: ClipboardPasting = ClipboardPasterStub(),
    onEvent: @escaping (LauncherEvent) -> Void = { _ in }
  ) -> LauncherStore {
    LauncherStore(
      settingsStore: settingsStore ?? SettingsStore(userDefaults: makeTestUserDefaults()),
      catalog: catalog ?? CatalogStub(applications: applications),
      calculator: calculator,
      writeToClipboard: writeToClipboard,
      launchApplication: launchApplication,
      launchHistory: launchHistory
        ?? RecencyStore.applicationLaunches(userDefaults: makeTestUserDefaults()),
      shortcutCatalog: shortcutCatalog ?? ShortcutCatalogStub(shortcuts: shortcuts),
      runShortcut: runShortcut,
      shortcutRunHistory: shortcutRunHistory
        ?? RecencyStore.shortcutRuns(userDefaults: makeTestUserDefaults()),
      performSystemCommand: performSystemCommand,
      emojiHistory: emojiHistory ?? EmojiHistoryStore(userDefaults: makeTestUserDefaults()),
      revealInFinder: revealInFinder,
      fileSearcher: fileSearcher,
      runningApplicationController: runningApplicationController
        ?? RunningApplicationControllerStub(),
      openQuicklink: openQuicklink,
      quicklinkHistory: quicklinkHistory
        ?? RecencyStore.quicklinkOpens(userDefaults: makeTestUserDefaults()),
      clipboardHistory: clipboardHistory ?? ClipboardHistoryStore(fileURL: nil),
      clipboardPaster: clipboardPaster,
      onEvent: onEvent
    )
  }

  func shortcut(_ name: String, id: String) -> AppleShortcut {
    AppleShortcut(id: id, name: name, subtitle: "", acceptsInput: false)
  }

  func application(_ name: String, id: String) -> InstalledApplication {
    InstalledApplication(
      displayName: name,
      bundleIdentifier: id,
      url: URL(fileURLWithPath: "/Applications/\(name).app")
    )
  }

  func waitForApplications(_ store: LauncherStore) async {
    while store.isLoading {
      await Task.yield()
    }
  }

  func waitForShortcuts(_ store: LauncherStore) async {
    while store.isLoadingShortcuts {
      await Task.yield()
    }
  }
}

struct CatalogStub: ApplicationCatalogLoading {
  let applications: [InstalledApplication]

  func load() async throws -> [InstalledApplication] {
    applications
  }
}

struct FileSearcherStub: FileSearching {
  let results: [FileSearchResult]

  func search(query: String) async throws -> [FileSearchResult] {
    results
  }
}

@MainActor
final class RecordingFileSearcher: FileSearching {
  private(set) var queries = [String]()

  func search(query: String) async throws -> [FileSearchResult] {
    queries.append(query)

    return []
  }
}

struct FailingCatalogStub: ApplicationCatalogLoading {
  func load() async throws -> [InstalledApplication] {
    throw TestError.catalogUnavailable
  }
}

struct ShortcutCatalogStub: ShortcutCatalogLoading {
  let shortcuts: [AppleShortcut]

  func cachedShortcuts() -> [AppleShortcut]? {
    nil
  }

  func load() async throws -> [AppleShortcut] {
    shortcuts
  }
}

@MainActor
final class MutableShortcutCatalog: ShortcutCatalogLoading {
  var cached: [AppleShortcut]?
  var current: [AppleShortcut]
  var error: Error?

  init(cached: [AppleShortcut]? = nil, current: [AppleShortcut]) {
    self.cached = cached
    self.current = current
  }

  func cachedShortcuts() -> [AppleShortcut]? {
    cached
  }

  func load() async throws -> [AppleShortcut] {
    if let error { throw error }

    return current
  }
}

struct ShortcutRunnerStub {
  var error: Error?

  init(error: Error? = nil) {
    self.error = error
  }

  func run(_ shortcut: AppleShortcut) async throws {
    if let error {
      throw error
    }
  }
}

@MainActor
final class RecordingShortcutRunner {
  private(set) var lastRunShortcut: AppleShortcut?

  func run(_ shortcut: AppleShortcut) async throws {
    lastRunShortcut = shortcut
  }
}

@MainActor
final class RecordingClipboard {
  private(set) var text: String?

  func write(_ text: String) {
    self.text = text
  }
}

struct LauncherStub {
  var error: Error?

  init(error: Error? = nil) {
    self.error = error
  }

  func open(_ application: InstalledApplication) async throws {
    if let error {
      throw error
    }
  }
}

enum TestError: LocalizedError {
  case catalogUnavailable
  case launchFailed

  var errorDescription: String? {
    switch self {
    case .catalogUnavailable:
      return "Catalog unavailable"
    case .launchFailed:
      return "Launch failed"
    }
  }
}

@MainActor
private final class ControlledCatalog: ApplicationCatalogLoading {
  private(set) var loadCount = 0
  private var continuations = [CheckedContinuation<[InstalledApplication], Error>]()

  func load() async throws -> [InstalledApplication] {
    loadCount += 1

    return try await withCheckedThrowingContinuation { continuation in
      continuations.append(continuation)
    }
  }

  func resumeNext(returning applications: [InstalledApplication]) {
    continuations.removeFirst().resume(returning: applications)
  }

  func cancelNext() {
    continuations.removeFirst().resume(throwing: CancellationError())
  }

  func waitForLoadCount(_ expectedCount: Int) async {
    while loadCount < expectedCount {
      await Task.yield()
    }
  }
}
