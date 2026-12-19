import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class LauncherStore: ObservableObject {
  private static func emoji(for values: [String]) -> [Emoji] {
    values.compactMap { Emoji.byValue[$0] }
  }

  let chat: ChatStore

  @Published var query = "" {
    didSet {
      armedCommand = nil
      pendingConfirmation = nil
      refreshCurrentResults()
      selectFirstResult()

      if actionError?.mode == mode { actionError = nil }
    }
  }

  @Published private(set) var mode = LauncherMode.applications
  @Published private(set) var applications = [InstalledApplication]()
  @Published private(set) var filteredResults = [ApplicationSearchResult]()
  @Published private(set) var catalogErrorMessage: String?
  @Published private(set) var isLoading = false
  @Published private(set) var calculatorResult: CalculatorResult?
  @Published private(set) var keywordQuicklinkMatch: QuicklinkMatcher.Match?
  @Published private(set) var filteredQuicklinks = [Quicklink]()
  @Published private(set) var webSearchMatch: QuicklinkMatcher.Match?
  @Published private(set) var shortcuts = [AppleShortcut]()
  @Published private(set) var filteredShortcuts = [AppleShortcut]()
  @Published private(set) var shortcutCatalogErrorMessage: String?
  @Published private(set) var isLoadingShortcuts = false
  @Published private(set) var filteredEmoji = [Emoji]()
  @Published private(set) var recentEmoji = [Emoji]()
  @Published private(set) var fileResults = [FileSearchResult]()
  @Published private(set) var isSearchingFiles = false
  @Published private(set) var fileSearchErrorMessage: String?
  @Published private(set) var filteredSystemCommands = [SystemCommand]()
  @Published private(set) var filteredClipboardItems = [ClipboardItem]()
  @Published private(set) var armedCommand: SystemCommand?
  @Published private(set) var filteredRunningApplications = [RunningApplication]()
  @Published private(set) var pendingConfirmation: RunningApplicationConfirmation?
  @Published private(set) var selectedResultID: LauncherResultID?
  @Published private(set) var selectionScrollRequest = 0
  @Published private(set) var focusRequest = 0

  var actionErrorMessage: String? {
    actionError?.mode == mode ? actionError?.message : nil
  }

  var isCalculatorSelected: Bool {
    selectedResultID == .calculator
  }

  var resultCount: Int {
    resultIDs.count
  }

  var quicklinkResultCount: Int {
    (keywordQuicklinkMatch == nil ? 0 : 1) + filteredQuicklinks.count
      + (webSearchMatch == nil ? 0 : 1)
  }

  var handlesRunningApplicationCommands: Bool {
    mode == .running
  }

  var handlesClipboardCommands: Bool {
    mode == .clipboard
  }

  var pastesIntoPreviousApp: Bool {
    clipboardPaster.canPaste
  }

  var clipboardActionTitle: String {
    pastesIntoPreviousApp ? "Paste" : "Copy"
  }

  var displayedEmoji: [Emoji] {
    let emoji = preferredEmoji

    guard query.isEmpty else { return emoji }

    let recentIDs = Set(recentEmoji.map(\.id))

    return recentEmoji + emoji.filter { !recentIDs.contains($0.id) }
  }

  var selectedClipboardItem: ClipboardItem? {
    selected(in: filteredClipboardItems, as: { .clipboardItem($0) })
  }

  var selectedFileResult: FileSearchResult? {
    selected(in: fileResults, as: { .file($0) })
  }

  var selectedEmoji: Emoji? {
    selected(in: displayedEmoji, as: { .emoji($0) })
  }

  var selectedRevealableURL: URL? {
    switch mode {
    case .applications:
      guard isApplicationSelected,
        let application = selected(in: filteredResults, as: { $0 })?.application,
        !application.isSystemSettingsItem
      else {
        return nil
      }

      return application.url
    case .files:
      return selectedFileResult?.url
    case .running:
      return selectedRunningApplication?.bundleURL
    case .chat, .clipboard, .emoji, .shortcuts, .systemCommands:
      return nil
    }
  }

  private let settingsStore: SettingsStore
  private let catalog: ApplicationCatalogLoading
  private let calculator: CalculatorEngine
  private let writeToClipboard: @MainActor (String) -> Void
  private let launchApplication: @MainActor (InstalledApplication) async throws -> Void
  private let shortcutCatalog: ShortcutCatalogLoading
  private let runShortcut: @MainActor (AppleShortcut) async throws -> Void
  private let performSystemCommand: @MainActor (SystemCommand) async throws -> Void
  private let revealInFinder: @MainActor (URL) -> Void
  private let runningApplicationController: RunningApplicationControlling
  private let openQuicklink: @MainActor (URL, Quicklink.Target) async throws -> Void
  private let quicklinkHistory: RecencyStore
  private let emojiHistory: EmojiHistoryStore
  private let clipboardHistory: ClipboardHistoryStore
  private let clipboardPaster: ClipboardPasting
  private let applicationController: RankedCatalog<ApplicationSearchResult>
  private let shortcutController: RankedCatalog<AppleShortcut>
  private let systemCommandController: RankedCatalog<SystemCommand>
  private let fileController: LauncherFileController
  private let onEvent: (LauncherEvent) -> Void

  private var currencyRates: CurrencyRates?
  private let applicationLoader = CatalogLoader<InstalledApplication>()
  private let shortcutsLoader = CatalogLoader<AppleShortcut>()
  private var excludedApplicationPaths = Set<String>()
  private var applicationAliases = [String: String]()
  private var applicationSettingsSubscription: AnyCancellable?
  private var applicationSearchOptions = ApplicationSearchOptions()
  private var applicationSearchSubscription: AnyCancellable?
  private var catalogComposition: CatalogComposition?
  private var quicklinkSubscription: AnyCancellable?
  private var quicklinkMatcher = QuicklinkMatcher(quicklinks: [])
  private var webSearchQuicklink: Quicklink?
  private var quicklinkUses: [String: Date]
  private var emojiIndex: EmojiRanker.Index?
  private var hasShownCachedShortcuts = false
  private var runningShortcutIDs = Set<AppleShortcut.ID>()
  private var lastPointerLocation: NSPoint?
  private var runningApplicationIndex: SearchIndex<RunningApplication>?
  private var runningApplicationObservation: AnyObject?
  private var clipboardIndex = ClipboardSearchIndex(items: [])
  private var clipboardSubscription: AnyCancellable?
  private var modeSettingsSubscription: AnyCancellable?
  @Published private var actionError: ActionError?

  private var preferredEmoji: [Emoji] {
    guard !EmojiRanker.requestsSkinTone(query) else { return filteredEmoji }

    return Emoji.withPreferredSkinTone(filteredEmoji, settingsStore.preferredEmojiSkinTone)
  }

  private var isApplicationSelected: Bool {
    switch selectedResultID {
    case .application, nil: true
    default: false
    }
  }

  private var selectedRunningApplication: RunningApplication? {
    selected(in: filteredRunningApplications, as: { .runningApplication($0) })
  }

  private var resultIDs: [LauncherResultID] {
    switch mode {
    case .applications:
      (keywordQuicklinkMatch.map { [.quicklink($0.quicklink.id)] } ?? [])
        + (calculatorResult == nil ? [] : [.calculator])
        + filteredResults.map(\.id)
        + filteredQuicklinks.map { .quicklink($0.id) }
        + (webSearchMatch == nil ? [] : [.webSearch])
    case .chat: []
    case .clipboard:
      filteredClipboardItems.map { .clipboardItem($0.id) }
    case .emoji:
      displayedEmoji.map { .emoji($0.id) }
    case .files:
      fileResults.map { .file($0.id) }
    case .running:
      filteredRunningApplications.map { .runningApplication($0.id) }
    case .shortcuts:
      filteredShortcuts.map { .shortcut($0.id) }
    case .systemCommands:
      filteredSystemCommands.map { .systemCommand($0.id) }
    }
  }

  init(
    settingsStore: SettingsStore = SettingsStore(),
    chatModel: ChatModel = LocalChatModel(),
    catalog: ApplicationCatalogLoading = ApplicationCatalog(),
    calculator: CalculatorEngine = CalculatorEngine(),
    writeToClipboard: @escaping @MainActor (String) -> Void = Pasteboard.write,
    launchApplication: @escaping @MainActor (InstalledApplication) async throws -> Void =
      ApplicationLauncher().open,
    launchHistory: RecencyStore = .applicationLaunches(),
    shortcutCatalog: ShortcutCatalogLoading = ShortcutCatalog(),
    runShortcut: @escaping @MainActor (AppleShortcut) async throws -> Void = ShortcutRunner().run,
    shortcutRunHistory: RecencyStore = .shortcutRuns(),
    performSystemCommand: @escaping @MainActor (SystemCommand) async throws -> Void =
      SystemCommandRunner().run,
    emojiHistory: EmojiHistoryStore = EmojiHistoryStore(),
    revealInFinder: @escaping @MainActor (URL) -> Void = {
      NSWorkspace.shared.activateFileViewerSelecting([$0])
    },
    fileSearcher: FileSearching = SpotlightFileSearchService(),
    runningApplicationController: RunningApplicationControlling =
      WorkspaceRunningApplicationController(),
    openQuicklink: @escaping @MainActor (URL, Quicklink.Target) async throws -> Void =
      QuicklinkOpener().open,
    quicklinkHistory: RecencyStore = .quicklinkOpens(),
    clipboardHistory: ClipboardHistoryStore = ClipboardHistoryStore(fileURL: nil),
    clipboardPaster: ClipboardPasting = KeystrokeClipboardPaster(),
    onEvent: @escaping (LauncherEvent) -> Void = { _ in }
  ) {
    self.settingsStore = settingsStore
    chat = ChatStore(model: chatModel)
    self.catalog = catalog
    self.calculator = calculator
    self.writeToClipboard = writeToClipboard
    self.launchApplication = launchApplication
    self.shortcutCatalog = shortcutCatalog
    self.runShortcut = runShortcut
    self.performSystemCommand = performSystemCommand
    self.emojiHistory = emojiHistory
    self.revealInFinder = revealInFinder
    applicationController = RankedCatalog(history: launchHistory)
    shortcutController = RankedCatalog(history: shortcutRunHistory)
    systemCommandController = RankedCatalog(history: launchHistory)
    systemCommandController.replace(SystemCommand.allCases)
    fileController = LauncherFileController(searcher: fileSearcher)
    self.runningApplicationController = runningApplicationController
    self.openQuicklink = openQuicklink
    self.quicklinkHistory = quicklinkHistory
    quicklinkUses = quicklinkHistory.load()
    self.clipboardHistory = clipboardHistory
    self.clipboardPaster = clipboardPaster
    self.onEvent = onEvent

    applicationSettingsSubscription = settingsStore.$excludedApplications
      .combineLatest(settingsStore.$applicationCustomizations)
      .sink { [weak self] exclusions, customizations in
        guard let self else { return }

        excludedApplicationPaths = Set(exclusions.keys)
        applicationAliases = customizations.compactMapValues(\.alias)
        catalogComposition = nil
        refreshApplications()
        reloadRunningApplications()
        reselectApplicationResultIfNeeded()
      }

    quicklinkSubscription = settingsStore.$quicklinks
      .combineLatest(settingsStore.$webSearchQuicklinkID)
      .sink { [weak self] quicklinks, webSearchID in
        guard let self else { return }

        quicklinkMatcher = QuicklinkMatcher(quicklinks: quicklinks)
        webSearchQuicklink = quicklinks.first { $0.id == webSearchID && $0.acceptsQuery }
        refreshApplications()
        reselectApplicationResultIfNeeded()
      }

    applicationSearchSubscription = Publishers.CombineLatest4(
      settingsStore.$showsSystemCommands,
      settingsStore.$showsCalculatorResults,
      settingsStore.$showsQuicklinkKeywordMatches,
      settingsStore.$showsQuicklinkNameMatches
    )
    .map(ApplicationSearchOptions.init)
    .sink { [weak self] options in
      self?.setApplicationSearchOptions(options)
    }

    clipboardSubscription = clipboardHistory.$items
      .sink { [weak self] items in
        self?.replaceClipboardItems(with: items)
      }

    modeSettingsSubscription = settingsStore.$enabledModes
      .sink { [weak self] enabledModes in
        guard let self, !enabledModes.contains(mode) else { return }

        transition(to: .applications)
      }
  }

  func setCurrencyRates(_ rates: CurrencyRates?) {
    guard rates != currencyRates else {
      return
    }

    currencyRates = rates
    guard mode == .applications else { return }

    let hadCalculatorResult = calculatorResult != nil
    calculatorResult = evaluateCalculator()
    if hadCalculatorResult != (calculatorResult != nil) {
      reselectApplicationResultIfNeeded()
    }
  }

  func updateQuery(_ value: String) {
    guard mode != .chat, let prefix = value.first,
      let requestedMode = LauncherMode.requested(byPrefix: prefix),
      settingsStore.isEnabled(requestedMode)
    else {
      query = value

      return
    }

    transition(to: requestedMode, query: String(value.dropFirst()))
  }

  func cycleMode(backwards: Bool = false) {
    var nextMode = backwards ? mode.previous : mode.next

    while !settingsStore.isEnabled(nextMode) {
      nextMode = backwards ? nextMode.previous : nextMode.next
    }

    transition(to: nextMode)
  }

  func loadApplications() {
    catalogErrorMessage = nil
    let catalog = catalog
    applicationLoader.load(
      operation: catalog.load,
      onLoadingChange: { [weak self] in self?.isLoading = $0 },
      completion: { [weak self] result in
        guard let self else { return }

        switch result {
        case .success(let applications):
          replaceApplications(with: applications)
        case .failure(let error):
          replaceApplications(with: [])
          catalogErrorMessage =
            "Couldn’t load installed applications. \(error.localizedDescription)"
        }

        if mode == .applications { selectFirstResult() }
      }
    )
  }

  func loadShortcuts() {
    if !hasShownCachedShortcuts {
      hasShownCachedShortcuts = true
      if let cachedShortcuts = shortcutCatalog.cachedShortcuts() {
        replaceShortcuts(with: cachedShortcuts)
        if mode == .shortcuts { selectFirstResult() }
      }
    }

    shortcutCatalogErrorMessage = nil
    let shortcutCatalog = shortcutCatalog
    shortcutsLoader.load(
      operation: shortcutCatalog.load,
      onLoadingChange: { [weak self] in self?.isLoadingShortcuts = $0 },
      completion: { [weak self] result in
        guard let self else { return }

        switch result {
        case .success(let shortcuts):
          guard shortcuts != self.shortcuts else { return }

          replaceShortcuts(with: shortcuts)
        case .failure(let error):
          guard shortcuts.isEmpty else { return }

          shortcutCatalogErrorMessage = "Couldn’t load shortcuts. \(error.localizedDescription)"
        }

        if mode == .shortcuts { keepSelectionOrSelectFirst() }
      }
    )
  }

  func alias(for application: InstalledApplication) -> String? {
    applicationAliases[application.persistenceKey]
  }

  func select(_ id: LauncherResultID) {
    if id != selectedResultID { armedCommand = nil }

    selectedResultID = id
  }

  func selectOnHover(_ id: LauncherResultID) {
    guard pointerDidMove() else { return }

    select(id)
  }

  func moveSelection(_ direction: MoveCommandDirection) {
    pendingConfirmation = nil
    lastPointerLocation = NSEvent.mouseLocation
    armedCommand = nil
    selectedResultID = movedSelection(
      direction,
      results: resultIDs,
      selectedID: selectedResultID,
      step: mode.allowsHorizontalNavigation ? LauncherLayout.emojiColumnCount : 1
    )
  }

  func openSelectedResult() {
    switch mode {
    case .applications:
      switch selectedResultID {
      case .calculator:
        copyCalculatorResult()
      case .quicklink(let id):
        if let match = quicklinkMatch(for: id) { open(match) }
      case .webSearch:
        openWebSearch()
      default:
        if let result = selected(in: filteredResults, as: { $0 }) {
          switch result {
          case .application(let application): open(application)
          case .systemCommand(let command): run(command)
          }
        }
      }
    case .chat:
      if chat.submit(query) { query = "" }
    case .clipboard:
      if let item = selectedClipboardItem { paste(item) }
    case .emoji:
      if let emoji = selected(in: displayedEmoji, as: { .emoji($0) }) { paste(emoji) }
    case .files:
      if let file = selectedFileResult { open(file) }
    case .running:
      if pendingConfirmation != nil {
        confirmPendingAction()
      } else if let application = selectedRunningApplication {
        switchTo(application)
      }
    case .shortcuts:
      if let shortcut = selected(in: filteredShortcuts, as: { .shortcut($0) }) { run(shortcut) }
    case .systemCommands:
      if let command = selected(in: filteredSystemCommands, as: { .systemCommand($0) }) {
        run(command)
      }
    }
  }

  func newChat() {
    chat.reset()
    query = ""
    focusRequest &+= 1
  }

  func revealSelectedResult() {
    if mode == .chat {
      if let reply = chat.copyableReply {
        writeToClipboard(reply)
      }
      return
    }

    if mode == .clipboard {
      if let item = selectedClipboardItem { copy(item) }

      return
    }

    if mode == .emoji {
      if let emoji = selected(in: displayedEmoji, as: { .emoji($0) }) { copy(emoji) }

      return
    }

    guard let url = selectedRevealableURL else { return }

    revealInFinder(url)
    query = ""
    onEvent(.itemRevealed)
  }

  func open(_ application: InstalledApplication) {
    selectedResultID = .application(application.id)
    actionError = nil
    onEvent(.launchStarted)

    let launchApplication = launchApplication
    perform(
      operation: { try await launchApplication(application) },
      onSuccess: { [weak self] in
        guard let self else { return }

        applicationController.record(key: application.persistenceKey)
        query = ""
        onEvent(.launchSucceeded)
      },
      onFailure: { [weak self] error in
        self?.actionError = ActionError(
          mode: .applications,
          message: "Couldn’t open \(application.displayName). \(error.localizedDescription)"
        )
      }
    )
  }

  func open(_ match: QuicklinkMatcher.Match) {
    let quicklink = match.quicklink
    actionError = nil

    if quicklink.acceptsQuery, match.argument.isEmpty, let keyword = quicklink.keyword {
      query = "\(keyword) "

      return
    }

    guard let url = quicklink.url(argument: match.argument) else {
      actionError = ActionError(
        mode: .applications,
        message: "Couldn’t open \(quicklink.name). Its URL isn’t valid."
      )

      return
    }

    let openQuicklink = openQuicklink
    perform(
      operation: { try await openQuicklink(url, quicklink.target) },
      onSuccess: { [weak self] in
        guard let self else { return }

        quicklinkUses = quicklinkHistory.record(key: quicklink.id.uuidString)
        query = ""
        onEvent(.quicklinkOpened)
      },
      onFailure: { [weak self] error in
        self?.actionError = ActionError(
          mode: .applications,
          message: "Couldn’t open \(quicklink.name). \(error.localizedDescription)"
        )
      }
    )
  }

  func openWebSearch() {
    guard mode == .applications, let webSearchMatch else { return }

    open(webSearchMatch)
  }

  func copyCalculatorResult() {
    guard let calculatorResult else {
      return
    }

    writeToClipboard(calculatorResult.copyText)
    query = ""
    onEvent(.calculatorResultCopied)
  }

  func paste(_ emoji: Emoji) {
    guard clipboardPaster.canPaste else {
      copy(emoji)

      return
    }

    choose(emoji)
    onEvent(.emojiPasted)
    clipboardPaster.paste()
  }

  func copy(_ emoji: Emoji) {
    choose(emoji)
    onEvent(.emojiCopied)
  }

  func paste(_ item: ClipboardItem) {
    guard clipboardPaster.canPaste else {
      copy(item)

      return
    }

    restoreToClipboard(item)
    onEvent(.clipboardItemPasted)
    clipboardPaster.paste()
  }

  func copy(_ item: ClipboardItem) {
    restoreToClipboard(item)
    onEvent(.clipboardItemCopied)
  }

  func deleteSelectedClipboardItem() {
    guard mode == .clipboard, let item = selectedClipboardItem else { return }

    let index = filteredClipboardItems.firstIndex(of: item) ?? 0
    clipboardHistory.remove(id: item.id)

    let remainingItems = filteredClipboardItems
    if !remainingItems.isEmpty {
      selectedResultID = .clipboardItem(remainingItems[min(index, remainingItems.count - 1)].id)
      selectionScrollRequest &+= 1
    }
  }

  func clearClipboardHistory() {
    clipboardHistory.removeAll()
  }

  func open(_ file: FileSearchResult) {
    selectedResultID = .file(file.id)
    actionError = nil

    guard NSWorkspace.shared.open(file.url) else {
      actionError = ActionError(
        mode: .files,
        message: "Couldn’t open \(file.displayName). The item could not be opened."
      )

      return
    }

    query = ""
    onEvent(.fileOpened)
  }

  func run(_ shortcut: AppleShortcut) {
    guard !shortcut.acceptsInput,
      runningShortcutIDs.insert(shortcut.id).inserted
    else {
      return
    }

    selectedResultID = .shortcut(shortcut.id)
    actionError = nil
    onEvent(.shortcutRunStarted)

    let runShortcut = runShortcut
    perform(
      operation: { [weak self] in
        defer { self?.runningShortcutIDs.remove(shortcut.id) }
        try await runShortcut(shortcut)
      },
      onSuccess: { [weak self] in
        guard let self else { return }

        shortcutController.record(key: shortcut.persistenceKey)
        query = ""
      },
      onFailure: { [weak self] error in
        self?.actionError = ActionError(
          mode: .shortcuts,
          message: "Couldn’t run \(shortcut.name). \(error.localizedDescription)"
        )
      }
    )
  }

  func run(_ command: SystemCommand) {
    selectedResultID = .systemCommand(command.id)

    guard !command.requiresConfirmation || armedCommand == command else {
      armedCommand = command

      return
    }

    armedCommand = nil
    actionError = nil
    onEvent(.systemCommandStarted)

    let mode = mode
    let performSystemCommand = performSystemCommand
    perform(
      operation: { try await performSystemCommand(command) },
      onSuccess: { [weak self] in
        guard let self else { return }

        applicationController.record(key: command.persistenceKey)
        systemCommandController.reloadHistory()
        query = ""
      },
      onFailure: { [weak self] error in
        self?.actionError = ActionError(
          mode: mode,
          message: "Couldn’t run \(command.title). \(error.localizedDescription)"
        )
      }
    )
  }

  func cancelConfirmation() {
    armedCommand = nil
  }

  func switchTo(_ application: RunningApplication) {
    selectedResultID = .runningApplication(application.id)
    pendingConfirmation = nil

    guard
      attempt("switch to", application, { try runningApplicationController.activate($0) })
    else {
      return
    }

    query = ""
    onEvent(.runningApplicationActivated)
  }

  func perform(_ command: RunningApplicationCommand) {
    guard mode == .running else { return }

    actionError = nil
    pendingConfirmation = nil

    let controller = runningApplicationController
    switch (command, selectedRunningApplication) {
    case (.quitAll, _):
      let applications = filteredRunningApplications.filter { !$0.isFinder }
      if !applications.isEmpty { pendingConfirmation = .quitAll(applications) }
    case (_, nil):
      return
    case (.forceQuit, let application?):
      pendingConfirmation = .forceQuit(application)
    case (.hide, let application?):
      attempt("hide", application, controller.hide)
    case (.hideOthers, let application?):
      guard attempt("hide apps other than", application, controller.hideOthers) else { return }

      query = ""
      onEvent(.runningApplicationActivated)
    case (.quit, let application?):
      attempt("quit", application, controller.quit)
    case (.relaunch, let application?):
      perform(
        operation: { try await controller.relaunch(application) },
        onSuccess: {},
        onFailure: { [weak self] error in
          self?.actionError = ActionError(
            mode: .running,
            message: "Couldn’t relaunch \(application.displayName). \(error.localizedDescription)"
          )
        }
      )
      query = ""
      onEvent(.runningApplicationActivated)
    }
  }

  func confirmPendingAction() {
    guard let confirmation = pendingConfirmation else { return }

    pendingConfirmation = nil
    let controller = runningApplicationController
    switch confirmation {
    case .forceQuit(let application):
      attempt("force quit", application, controller.forceQuit)
    case .quitAll(let applications):
      for application in applications {
        attempt("quit", application, controller.quit)
      }
    }
  }

  func cancelPendingAction() {
    pendingConfirmation = nil
  }

  func didHide() {
    chat.stop()
    pendingConfirmation = nil
    stopRunningApplications()
  }

  func clearActionError() {
    actionError = nil
  }

  func prepareForActivation(mode requestedMode: LauncherMode? = nil) {
    armedCommand = nil

    if let requestedMode {
      actionError = nil
      transition(to: requestedMode)
    } else if let actionError {
      transition(to: actionError.mode, query: nil)
    } else {
      transition(to: .applications)
    }

    focusRequest &+= 1
  }

  private func perform(
    operation: @escaping () async throws -> Void,
    onSuccess: @escaping () -> Void,
    onFailure: @escaping (Error) -> Void
  ) {
    Task {
      do {
        try await operation()

        guard !Task.isCancelled else { return }

        onSuccess()
      } catch is CancellationError {
        return
      } catch {
        onFailure(error)
      }
    }
  }

  private func setApplicationSearchOptions(_ options: ApplicationSearchOptions) {
    guard options != applicationSearchOptions else { return }

    applicationSearchOptions = options
    catalogComposition = nil
    refreshApplications()
    reselectApplicationResultIfNeeded()
  }

  private func transition(to mode: LauncherMode, query: String? = "") {
    let mode = settingsStore.isEnabled(mode) ? mode : .applications
    if self.mode == .chat { chat.stop() }
    if mode == .chat { chat.checkAvailability() }
    self.mode = mode
    pendingConfirmation = nil

    if mode == .running {
      startRunningApplications()
    } else {
      stopRunningApplications()
    }

    if let query {
      self.query = query
    } else {
      refreshCurrentResults()
      selectFirstResult()
    }

    if mode == .shortcuts { loadShortcuts() }
  }

  private func pointerDidMove() -> Bool {
    let pointerLocation = NSEvent.mouseLocation

    guard pointerLocation != lastPointerLocation else {
      return false
    }

    lastPointerLocation = pointerLocation

    return true
  }

  private func movedSelection<ID: Equatable>(
    _ direction: MoveCommandDirection,
    results: [ID],
    selectedID: ID?,
    step: Int = 1
  ) -> ID? {
    guard !results.isEmpty else {
      return nil
    }

    let currentIndex = selectedID.flatMap(results.firstIndex(of:)) ?? 0
    let nextIndex: Int

    switch direction {
    case .down:
      nextIndex = min(currentIndex + step, results.count - 1)
    case .up:
      nextIndex = max(currentIndex - step, 0)
    case .left:
      nextIndex = max(currentIndex - 1, 0)
    case .right:
      nextIndex = min(currentIndex + 1, results.count - 1)
    default:
      return selectedID
    }

    selectionScrollRequest &+= 1

    return results[nextIndex]
  }

  private func reselectApplicationResultIfNeeded() {
    guard mode == .applications else { return }

    if selectedResultID == .webSearch {
      selectFirstResult()
    } else {
      keepSelectionOrSelectFirst()
    }
  }

  private func selectFirstResult() {
    selectedResultID = resultIDs.first
    selectionScrollRequest &+= 1
  }

  private func keepSelectionOrSelectFirst() {
    if let selectedResultID, resultIDs.contains(selectedResultID) { return }

    selectFirstResult()
  }

  private func selected<Item: Identifiable>(
    in items: [Item],
    as resultID: (Item.ID) -> LauncherResultID
  ) -> Item? {
    items.first { resultID($0.id) == selectedResultID } ?? items.first
  }

  private func replaceApplications(with applications: [InstalledApplication]) {
    self.applications = applications
    catalogComposition = nil
    refreshApplications()
  }

  private func replaceShortcuts(with shortcuts: [AppleShortcut]) {
    self.shortcuts = shortcuts
    shortcutController.replace(shortcuts)
    refreshShortcuts()
  }

  private func refreshCurrentResults() {
    calculatorResult = nil

    if mode != .files {
      fileController.cancel()
      isSearchingFiles = false
    }

    switch mode {
    case .applications: refreshApplications()
    case .chat: break
    case .clipboard: refreshClipboardItems()
    case .emoji:
      loadEmojiIfNeeded()
      filteredEmoji = emojiIndex?.ranked(query: query) ?? []
    case .files: searchFiles()
    case .running: refreshRunningApplications()
    case .shortcuts: refreshShortcuts()
    case .systemCommands: refreshSystemCommands()
    }
  }

  private func choose(_ emoji: Emoji) {
    writeToClipboard(emoji.value)
    emojiHistory.record(emoji)
    recentEmoji = Self.emoji(for: emojiHistory.load())
    transition(to: .applications)
  }

  private func loadEmojiIfNeeded() {
    guard emojiIndex == nil else { return }

    emojiIndex = EmojiRanker.Index(emoji: Emoji.catalog)
    recentEmoji = Self.emoji(for: emojiHistory.load())
  }

  func retryFileSearch() {
    guard mode == .files else { return }
    searchFiles()
  }

  private func searchFiles() {
    fileSearchErrorMessage = nil
    fileController.search(query: query) { [weak self] update in
      guard let self, mode == .files else { return }

      switch update {
      case .cleared:
        fileResults = []
        selectedResultID = nil
        isSearchingFiles = false
      case .searching:
        isSearchingFiles = true
      case .results(let results):
        fileResults = results
        selectedResultID = results.first.map { .file($0.id) }
        isSearchingFiles = false
      case .failed(let error):
        fileResults = []
        selectedResultID = nil
        fileSearchErrorMessage = "Couldn’t search files. \(error.localizedDescription)"
        isSearchingFiles = false
      }
    }
  }

  private func refreshApplications() {
    guard mode == .applications else { return }

    let hasQuery = !query.trimmingCharacters(in: .whitespaces).isEmpty
    let composition = CatalogComposition(
      includesSystemSettings: settingsStore.showsSystemSettingsItems && hasQuery,
      includesSystemCommands: applicationSearchOptions.includesSystemCommands && hasQuery
    )
    if catalogComposition != composition {
      var visibleApplications = applications.filter {
        !excludedApplicationPaths.contains($0.persistenceKey)
      }
      if composition.includesSystemSettings { visibleApplications += SystemSettingsCatalog.items }

      var results = visibleApplications.map(ApplicationSearchResult.application)
      if composition.includesSystemCommands {
        results += SystemCommand.allCases.map(ApplicationSearchResult.systemCommand)
      }

      applicationController.replace(results, aliases: applicationAliases)
      catalogComposition = composition
    }

    calculatorResult = evaluateCalculator()
    filteredResults = applicationController.ranked(query: query)
    refreshQuicklinks()
  }

  private func evaluateCalculator() -> CalculatorResult? {
    guard applicationSearchOptions.includesCalculator else { return nil }

    return calculator.evaluate(query, currencyRates: currencyRates)
  }

  private func refreshQuicklinks() {
    let keywordMatch =
      applicationSearchOptions.includesQuicklinkKeywords
      ? quicklinkMatcher.keywordMatch(for: query) : nil
    let keywordID = keywordMatch?.quicklink.id
    let searchText = query.trimmingCharacters(in: .whitespacesAndNewlines)

    keywordQuicklinkMatch = keywordMatch
    filteredQuicklinks =
      applicationSearchOptions.includesQuicklinkNames
      ? quicklinkMatcher.nameMatches(for: query, recency: quicklinkUses, excluding: keywordID)
      : []
    webSearchMatch = webSearchQuicklink.flatMap { quicklink in
      guard !searchText.isEmpty, quicklink.id != keywordID else { return nil }

      return QuicklinkMatcher.Match(quicklink: quicklink, argument: searchText)
    }
  }

  private func quicklinkMatch(for id: Quicklink.ID) -> QuicklinkMatcher.Match? {
    if let keywordQuicklinkMatch, keywordQuicklinkMatch.quicklink.id == id {
      return keywordQuicklinkMatch
    }

    return filteredQuicklinks.first { $0.id == id }.map {
      QuicklinkMatcher.Match(quicklink: $0, argument: "")
    }
  }

  private func startRunningApplications() {
    guard runningApplicationObservation == nil else { return }

    runningApplicationObservation = runningApplicationController.observeChanges { [weak self] in
      self?.reloadRunningApplications()
    }
    reloadRunningApplications()
  }

  private func stopRunningApplications() {
    runningApplicationObservation = nil
    runningApplicationIndex = nil
    filteredRunningApplications = []
  }

  private func reloadRunningApplications() {
    guard mode == .running, runningApplicationObservation != nil else { return }

    let applications = RunningApplicationCatalog.applications(
      from: runningApplicationController.candidates(),
      ownProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
      installed: self.applications,
      excludedPaths: excludedApplicationPaths
    )
    runningApplicationIndex = SearchIndex(applications)

    let runningIDs = Set(applications.map(\.id))
    if let pendingConfirmation,
      !pendingConfirmation.targets.allSatisfy({ runningIDs.contains($0.id) })
    {
      self.pendingConfirmation = nil
    }

    refreshRunningApplications()
    keepSelectionOrSelectFirst()
  }

  private func refreshRunningApplications() {
    guard mode == .running else { return }

    filteredRunningApplications = runningApplicationIndex?.ranked(query: query, recency: [:]) ?? []
  }

  @discardableResult
  private func attempt(
    _ verb: String,
    _ application: RunningApplication,
    _ action: @MainActor (RunningApplication) throws -> Void
  ) -> Bool {
    do {
      try action(application)

      return true
    } catch {
      actionError = ActionError(
        mode: .running,
        message: "Couldn’t \(verb) \(application.displayName). \(error.localizedDescription)"
      )

      return false
    }
  }

  private func refreshShortcuts() {
    guard mode == .shortcuts else { return }

    filteredShortcuts = shortcutController.ranked(query: query)
  }

  private func restoreToClipboard(_ item: ClipboardItem) {
    writeToClipboard(item.text)
    clipboardHistory.record(item.text, source: item.source)
    transition(to: .applications)
  }

  private func replaceClipboardItems(with items: [ClipboardItem]) {
    clipboardIndex = ClipboardSearchIndex(items: items)

    guard mode == .clipboard else { return }

    refreshClipboardItems()
    keepSelectionOrSelectFirst()
  }

  private func refreshClipboardItems() {
    guard mode == .clipboard else { return }

    filteredClipboardItems = clipboardIndex.matches(for: query)
  }

  private func refreshSystemCommands() {
    guard mode == .systemCommands else { return }

    filteredSystemCommands = systemCommandController.ranked(query: query)
  }
}

private struct ApplicationSearchOptions: Equatable {
  var includesSystemCommands = true
  var includesCalculator = true
  var includesQuicklinkKeywords = true
  var includesQuicklinkNames = true
}

private struct CatalogComposition: Equatable {
  let includesSystemSettings: Bool
  let includesSystemCommands: Bool
}

private struct ActionError {
  let mode: LauncherMode
  let message: String
}

enum LauncherEvent: Equatable {
  case calculatorResultCopied
  case clipboardItemCopied
  case clipboardItemPasted
  case emojiCopied
  case emojiPasted
  case fileOpened
  case itemRevealed
  case launchStarted
  case launchSucceeded
  case quicklinkOpened
  case runningApplicationActivated
  case shortcutRunStarted
  case systemCommandStarted

  var restoresPreviousFocus: Bool {
    switch self {
    case .calculatorResultCopied, .clipboardItemCopied, .clipboardItemPasted, .emojiCopied,
      .emojiPasted, .shortcutRunStarted, .systemCommandStarted:
      true
    case .fileOpened, .itemRevealed, .launchStarted, .launchSucceeded, .quicklinkOpened,
      .runningApplicationActivated:
      false
    }
  }
}

enum LauncherResultID: Hashable {
  case application(InstalledApplication.ID)
  case calculator
  case clipboardItem(ClipboardItem.ID)
  case emoji(Emoji.ID)
  case file(FileSearchResult.ID)
  case quicklink(Quicklink.ID)
  case runningApplication(RunningApplication.ID)
  case shortcut(AppleShortcut.ID)
  case systemCommand(SystemCommand.ID)
  case webSearch
}
