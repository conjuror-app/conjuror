import Combine
import Foundation

@MainActor
final class SettingsStore: ObservableObject {
  private struct HotKeyKeys {
    let code: UserDefaultsKey<Int>
    let displayName: UserDefaultsKey<String>
    let modifiers: UserDefaultsKey<Int>
    let initialized: UserDefaultsKey<Bool>?
  }

  private enum Key {
    static let maximumVisibleResults = UserDefaultsKey<Int>("settings.maximumVisibleResults")
    static let preferredEmojiSkinTone = UserDefaultsKey<String>("settings.preferredEmojiSkinTone")
    static let isFilesModuleEnabled = UserDefaultsKey<Bool>("settings.isFilesModuleEnabled")
    static let isEmojiModeEnabled = UserDefaultsKey<Bool>("settings.isEmojiModeEnabled")
    static let isShortcutsModeEnabled = UserDefaultsKey<Bool>("settings.isShortcutsModeEnabled")
    static let isClipboardHistoryEnabled = UserDefaultsKey<Bool>(
      "settings.isClipboardHistoryEnabled"
    )
    static let isClipboardRecordingPaused = UserDefaultsKey<Bool>(
      "settings.isClipboardRecordingPaused"
    )
    static let clipboardHistoryRetention = UserDefaultsKey<String>(
      "settings.clipboardHistoryRetention"
    )
    static let followsActivatedApplicationCursor = UserDefaultsKey<Bool>(
      "settings.followsActivatedApplicationCursor"
    )
    static let excludedApplications = UserDefaultsKey<[String: String]>(
      "settings.excludedApplications"
    )
    static let showsSystemSettingsItems = UserDefaultsKey<Bool>("settings.showsSystemSettingsItems")
    static let showsSystemCommands = UserDefaultsKey<Bool>("settings.showsSystemCommands")
    static let isSystemCommandsModeEnabled = UserDefaultsKey<Bool>(
      "settings.isSystemCommandsModeEnabled"
    )
    static let isChatModeEnabled = UserDefaultsKey<Bool>("settings.isChatModeEnabled")
    static let isRunningModeEnabled = UserDefaultsKey<Bool>("settings.isRunningModeEnabled")
    static let showsCalculatorResults = UserDefaultsKey<Bool>("settings.showsCalculatorResults")
    static let showsQuicklinkKeywordMatches = UserDefaultsKey<Bool>(
      "settings.showsQuicklinkKeywordMatches"
    )
    static let showsQuicklinkNameMatches = UserDefaultsKey<Bool>(
      "settings.showsQuicklinkNameMatches"
    )
    static let quicklinks = UserDefaultsKey<Data>("settings.quicklinks")
    static let webSearchQuicklinkID = UserDefaultsKey<String>("settings.webSearchQuicklinkID")
    static let applicationCustomizations = UserDefaultsKey<Data>(
      "settings.applicationCustomizations"
    )

    static func hotKeyKeys(for action: HotKeyAction) -> HotKeyKeys {
      let (prefix, initialized): (String, String?) =
        switch action {
        case .launcher: ("settings.hotKey", nil)
        case .shortcuts: ("settings.shortcutsHotKey", "settings.optionalHotKeysInitialized")
        case .emoji: ("settings.emojiHotKey", "settings.optionalHotKeysInitialized")
        case .files: ("settings.filesHotKey", "settings.filesHotKeyInitialized")
        case .clipboard: ("settings.clipboardHotKey", "settings.clipboardHotKeyInitialized")
        case .running: ("settings.runningHotKey", "settings.runningHotKeyInitialized")
        case .systemCommands:
          ("settings.systemCommandsHotKey", "settings.systemCommandsHotKeyInitialized")
        }

      return HotKeyKeys(
        code: UserDefaultsKey("\(prefix)Code"),
        displayName: UserDefaultsKey("\(prefix)DisplayName"),
        modifiers: UserDefaultsKey("\(prefix)Modifiers"),
        initialized: initialized.map(UserDefaultsKey.init)
      )
    }
  }

  nonisolated static let defaultMaximumVisibleResults = 7
  nonisolated static let maximumVisibleResultsRange = 3...10

  private static func clampResultCount(_ value: Int) -> Int {
    min(
      max(value, maximumVisibleResultsRange.lowerBound),
      maximumVisibleResultsRange.upperBound
    )
  }

  private static func loadHotKey(
    from userDefaults: UserDefaults,
    keys: HotKeyKeys
  ) -> HotKeyConfiguration? {
    guard let storedCode = userDefaults.value(for: keys.code),
      let storedModifiers = userDefaults.value(for: keys.modifiers),
      let code = UInt32(exactly: storedCode),
      let modifiers = UInt32(exactly: storedModifiers),
      let displayName = userDefaults.value(for: keys.displayName)
    else { return nil }

    return HotKeyConfiguration(
      keyCode: code,
      modifiers: modifiers,
      displayName: displayName
    )
  }

  @Published private(set) var maximumVisibleResults: Int
  @Published private(set) var preferredEmojiSkinTone: EmojiSkinTone
  @Published private(set) var isFilesModuleEnabled: Bool
  @Published private(set) var isEmojiModeEnabled: Bool
  @Published private(set) var isShortcutsModeEnabled: Bool
  @Published private(set) var isClipboardHistoryEnabled: Bool
  @Published private(set) var isClipboardRecordingPaused: Bool
  @Published private(set) var clipboardHistoryRetention: ClipboardHistoryRetention
  @Published private(set) var followsActivatedApplicationCursor: Bool
  @Published private(set) var excludedApplications: [String: String]
  @Published private(set) var showsSystemSettingsItems: Bool
  @Published private(set) var showsSystemCommands: Bool
  @Published private(set) var isSystemCommandsModeEnabled: Bool
  @Published private(set) var isChatModeEnabled: Bool
  @Published private(set) var isRunningModeEnabled: Bool
  @Published private(set) var showsCalculatorResults: Bool
  @Published private(set) var showsQuicklinkKeywordMatches: Bool
  @Published private(set) var showsQuicklinkNameMatches: Bool
  /// The modes that can be opened. Published after the setting that changed it is stored, so
  /// subscribers can rely on `isEnabled(_:)` agreeing with the value they receive.
  @Published private(set) var enabledModes = Set<LauncherMode>()
  @Published private(set) var quicklinks: [Quicklink]
  @Published private(set) var webSearchQuicklinkID: Quicklink.ID?
  @Published private(set) var applicationCustomizations: [String: ApplicationCustomization]

  var hotKeyConfiguration: HotKeyConfiguration {
    hotKeyConfigurations[.launcher] ?? .defaultValue
  }

  var webSearchQuicklink: Quicklink? {
    quicklinks.first { $0.id == webSearchQuicklinkID && $0.acceptsQuery }
  }

  @Published private var hotKeyConfigurations: [HotKeyAction: HotKeyConfiguration]

  private let userDefaults: UserDefaults

  init(userDefaults: UserDefaults = .standard) {
    self.userDefaults = userDefaults

    var hotKeyConfigurations = [HotKeyAction: HotKeyConfiguration]()
    var uninitializedActions = [HotKeyAction]()

    for action in HotKeyAction.allCases {
      let keys = Key.hotKeyKeys(for: action)
      let isInitialized = keys.initialized.flatMap(userDefaults.value(for:)) ?? false

      if keys.initialized != nil, !isInitialized { uninitializedActions.append(action) }

      hotKeyConfigurations[action] =
        Self.loadHotKey(from: userDefaults, keys: keys)
        ?? (isInitialized ? nil : action.initialConfiguration)
    }

    self.hotKeyConfigurations = hotKeyConfigurations

    let storedMaximum =
      userDefaults.value(for: Key.maximumVisibleResults)
      ?? Self.defaultMaximumVisibleResults
    maximumVisibleResults = Self.clampResultCount(storedMaximum)
    preferredEmojiSkinTone =
      userDefaults.value(for: Key.preferredEmojiSkinTone)
      .flatMap(EmojiSkinTone.init(rawValue:)) ?? .default
    isFilesModuleEnabled = userDefaults.value(for: Key.isFilesModuleEnabled) ?? true
    isEmojiModeEnabled = userDefaults.value(for: Key.isEmojiModeEnabled) ?? true
    isShortcutsModeEnabled = userDefaults.value(for: Key.isShortcutsModeEnabled) ?? true
    isClipboardHistoryEnabled = userDefaults.value(for: Key.isClipboardHistoryEnabled) ?? false
    isClipboardRecordingPaused = userDefaults.value(for: Key.isClipboardRecordingPaused) ?? false
    clipboardHistoryRetention =
      userDefaults.value(for: Key.clipboardHistoryRetention)
      .flatMap(ClipboardHistoryRetention.init(rawValue:)) ?? .default
    followsActivatedApplicationCursor =
      userDefaults.value(for: Key.followsActivatedApplicationCursor) ?? false
    excludedApplications = userDefaults.value(for: Key.excludedApplications) ?? [:]
    showsSystemSettingsItems = userDefaults.value(for: Key.showsSystemSettingsItems) ?? true
    let showsSystemCommands = userDefaults.value(for: Key.showsSystemCommands) ?? true
    self.showsSystemCommands = showsSystemCommands
    // System mode used to share the apps search toggle, so it starts from that choice.
    if let isEnabled = userDefaults.value(for: Key.isSystemCommandsModeEnabled) {
      isSystemCommandsModeEnabled = isEnabled
    } else {
      isSystemCommandsModeEnabled = showsSystemCommands
      userDefaults.set(showsSystemCommands, for: Key.isSystemCommandsModeEnabled)
    }
    isChatModeEnabled = userDefaults.value(for: Key.isChatModeEnabled) ?? true
    isRunningModeEnabled = userDefaults.value(for: Key.isRunningModeEnabled) ?? true
    showsCalculatorResults = userDefaults.value(for: Key.showsCalculatorResults) ?? true
    showsQuicklinkKeywordMatches =
      userDefaults.value(for: Key.showsQuicklinkKeywordMatches) ?? true
    showsQuicklinkNameMatches = userDefaults.value(for: Key.showsQuicklinkNameMatches) ?? true
    quicklinks =
      userDefaults.value(for: Key.quicklinks)
      .flatMap { try? JSONDecoder().decode([Quicklink].self, from: $0) } ?? Quicklink.builtIns
    webSearchQuicklinkID =
      userDefaults.value(for: Key.webSearchQuicklinkID)
      .map(UUID.init(uuidString:)) ?? Quicklink.defaultWebSearchID
    applicationCustomizations =
      userDefaults.value(for: Key.applicationCustomizations)
      .flatMap { try? JSONDecoder().decode([String: ApplicationCustomization].self, from: $0) }
      ?? [:]
    enabledModes = currentEnabledModes()

    for action in uninitializedActions {
      persistHotKey(hotKeyConfigurations[action], for: action)

      if let initialized = Key.hotKeyKeys(for: action).initialized {
        userDefaults.set(true, for: initialized)
      }
    }
  }

  func isEnabled(_ mode: LauncherMode) -> Bool {
    switch mode {
    case .applications: true
    case .clipboard: isClipboardHistoryEnabled
    case .emoji: isEmojiModeEnabled
    case .files: isFilesModuleEnabled
    case .chat: isChatModeEnabled
    case .running: isRunningModeEnabled
    case .shortcuts: isShortcutsModeEnabled
    case .systemCommands: isSystemCommandsModeEnabled
    }
  }

  func hotKeyConfiguration(for action: HotKeyAction) -> HotKeyConfiguration? {
    hotKeyConfigurations[action]
  }

  func setHotKeyConfiguration(
    _ configuration: HotKeyConfiguration?,
    for action: HotKeyAction = .launcher
  ) {
    guard configuration != nil || action != .launcher else { return }

    hotKeyConfigurations[action] = configuration
    persistHotKey(configuration, for: action)
  }

  func setMaximumVisibleResults(_ value: Int) {
    let clampedValue = Self.clampResultCount(value)
    maximumVisibleResults = clampedValue
    userDefaults.set(clampedValue, for: Key.maximumVisibleResults)
  }

  func setPreferredEmojiSkinTone(_ skinTone: EmojiSkinTone) {
    preferredEmojiSkinTone = skinTone
    userDefaults.set(skinTone.rawValue, for: Key.preferredEmojiSkinTone)
  }

  func setFilesModuleEnabled(_ isEnabled: Bool) {
    isFilesModuleEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isFilesModuleEnabled)
    refreshEnabledModes()
  }

  func setEmojiModeEnabled(_ isEnabled: Bool) {
    isEmojiModeEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isEmojiModeEnabled)
    refreshEnabledModes()
  }

  func setShortcutsModeEnabled(_ isEnabled: Bool) {
    isShortcutsModeEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isShortcutsModeEnabled)
    refreshEnabledModes()
  }

  func setClipboardHistoryEnabled(_ isEnabled: Bool) {
    isClipboardHistoryEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isClipboardHistoryEnabled)
    refreshEnabledModes()
  }

  func setClipboardRecordingPaused(_ isPaused: Bool) {
    isClipboardRecordingPaused = isPaused
    userDefaults.set(isPaused, for: Key.isClipboardRecordingPaused)
  }

  func setClipboardHistoryRetention(_ retention: ClipboardHistoryRetention) {
    clipboardHistoryRetention = retention
    userDefaults.set(retention.rawValue, for: Key.clipboardHistoryRetention)
  }

  func setFollowsActivatedApplicationCursor(_ followsCursor: Bool) {
    followsActivatedApplicationCursor = followsCursor
    userDefaults.set(followsCursor, for: Key.followsActivatedApplicationCursor)
  }

  func excludeApplication(_ application: InstalledApplication) {
    guard !application.isSystemSettingsItem else { return }

    var exclusions = excludedApplications
    exclusions[application.persistenceKey] = application.displayName
    setExcludedApplications(exclusions)
  }

  func removeExcludedApplication(at path: String) {
    var exclusions = excludedApplications
    exclusions.removeValue(forKey: path)
    setExcludedApplications(exclusions)
  }

  func setAlias(_ alias: String, for application: InstalledApplication) -> String? {
    let alias = alias.trimmingCharacters(in: .whitespacesAndNewlines)

    if !alias.isEmpty,
      let error = ApplicationCustomization.validationError(
        forAlias: alias,
        path: application.persistenceKey,
        among: applicationCustomizations
      )
    {
      return error
    }

    updateCustomization(for: application) { $0.alias = alias.isEmpty ? nil : alias }

    return nil
  }

  func setApplicationHotKey(
    _ configuration: HotKeyConfiguration?,
    for application: InstalledApplication
  ) {
    updateCustomization(for: application) { $0.hotKey = configuration }
  }

  func removeApplicationCustomization(at path: String) {
    var customizations = applicationCustomizations
    customizations.removeValue(forKey: path)
    setApplicationCustomizations(customizations)
  }

  @discardableResult
  func relocateApplicationCustomizations(
    installed applications: [InstalledApplication],
    fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
  ) -> Bool {
    let installedPaths = Set(applications.map(\.persistenceKey))
    let applicationsByBundleIdentifier = Dictionary(
      grouping: applications.filter { !$0.isSystemSettingsItem && $0.bundleIdentifier != nil },
      by: { $0.bundleIdentifier!.lowercased() }
    )
    var customizations = applicationCustomizations
    var didMove = false

    for (path, customization) in applicationCustomizations.sorted(by: { $0.key < $1.key })
    where !installedPaths.contains(path) {
      guard !path.hasPrefix("/Volumes/"), !fileExists(path),
        let bundleIdentifier = customization.bundleIdentifier?.lowercased(),
        let matches = applicationsByBundleIdentifier[bundleIdentifier], matches.count == 1,
        customizations[matches[0].persistenceKey] == nil
      else { continue }

      var moved = customization
      moved.name = matches[0].displayName
      customizations[path] = nil
      customizations[matches[0].persistenceKey] = moved
      didMove = true
    }

    if didMove { setApplicationCustomizations(customizations) }

    return didMove
  }

  func setShowsSystemSettingsItems(_ showsItems: Bool) {
    showsSystemSettingsItems = showsItems
    userDefaults.set(showsItems, for: Key.showsSystemSettingsItems)
  }

  func setShowsSystemCommands(_ showsCommands: Bool) {
    showsSystemCommands = showsCommands
    userDefaults.set(showsCommands, for: Key.showsSystemCommands)
  }

  func setSystemCommandsModeEnabled(_ isEnabled: Bool) {
    isSystemCommandsModeEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isSystemCommandsModeEnabled)
    refreshEnabledModes()
  }

  func setChatModeEnabled(_ isEnabled: Bool) {
    isChatModeEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isChatModeEnabled)
    refreshEnabledModes()
  }

  func setRunningModeEnabled(_ isEnabled: Bool) {
    isRunningModeEnabled = isEnabled
    userDefaults.set(isEnabled, for: Key.isRunningModeEnabled)
    refreshEnabledModes()
  }

  func setShowsCalculatorResults(_ showsResults: Bool) {
    showsCalculatorResults = showsResults
    userDefaults.set(showsResults, for: Key.showsCalculatorResults)
  }

  func setShowsQuicklinkKeywordMatches(_ showsMatches: Bool) {
    showsQuicklinkKeywordMatches = showsMatches
    userDefaults.set(showsMatches, for: Key.showsQuicklinkKeywordMatches)
  }

  func setShowsQuicklinkNameMatches(_ showsMatches: Bool) {
    showsQuicklinkNameMatches = showsMatches
    userDefaults.set(showsMatches, for: Key.showsQuicklinkNameMatches)
  }

  func saveQuicklink(_ quicklink: Quicklink) -> String? {
    if let error = Quicklink.validationError(for: quicklink, among: quicklinks) { return error }

    var quicklinks = quicklinks
    if let index = quicklinks.firstIndex(where: { $0.id == quicklink.id }) {
      quicklinks[index] = quicklink
    } else {
      quicklinks.append(quicklink)
    }
    setQuicklinks(quicklinks)

    return nil
  }

  func removeQuicklink(id: Quicklink.ID) {
    setQuicklinks(quicklinks.filter { $0.id != id })
  }

  func setWebSearchQuicklink(id: Quicklink.ID?) {
    webSearchQuicklinkID = id
    userDefaults.set(id?.uuidString ?? "", for: Key.webSearchQuicklinkID)
  }

  func restoreBuiltInQuicklinks() {
    var quicklinks = quicklinks

    for builtIn in Quicklink.builtIns where !quicklinks.contains(where: { $0.id == builtIn.id }) {
      let keywordIsTaken = quicklinks.contains {
        $0.keyword?.lowercased() == builtIn.keyword?.lowercased()
      }
      quicklinks.append(
        keywordIsTaken
          ? Quicklink(
            id: builtIn.id,
            name: builtIn.name,
            urlTemplate: builtIn.urlTemplate,
            target: builtIn.target
          )
          : builtIn
      )
    }

    setQuicklinks(quicklinks)
  }

  func resetToDefaults() {
    setMaximumVisibleResults(Self.defaultMaximumVisibleResults)
    setExcludedApplications([:])
    setApplicationCustomizations([:])
    setPreferredEmojiSkinTone(.default)

    for action in HotKeyAction.allCases {
      setHotKeyConfiguration(action.initialConfiguration, for: action)
    }
  }

  private func currentEnabledModes() -> Set<LauncherMode> {
    Set(LauncherMode.allCases.filter(isEnabled))
  }

  private func refreshEnabledModes() {
    let modes = currentEnabledModes()

    if enabledModes != modes { enabledModes = modes }
  }

  private func setExcludedApplications(_ exclusions: [String: String]) {
    excludedApplications = exclusions
    userDefaults.set(exclusions, for: Key.excludedApplications)
  }

  private func setQuicklinks(_ quicklinks: [Quicklink]) {
    self.quicklinks = quicklinks
    if let data = try? JSONEncoder().encode(quicklinks) {
      userDefaults.set(data, for: Key.quicklinks)
    }

    if webSearchQuicklinkID != nil, webSearchQuicklink == nil { setWebSearchQuicklink(id: nil) }
  }

  private func setApplicationCustomizations(
    _ customizations: [String: ApplicationCustomization]
  ) {
    let customizations = customizations.filter { !$0.value.isEmpty }
    applicationCustomizations = customizations

    if let data = try? JSONEncoder().encode(customizations) {
      userDefaults.set(data, for: Key.applicationCustomizations)
    }
  }

  private func updateCustomization(
    for application: InstalledApplication,
    _ change: (inout ApplicationCustomization) -> Void
  ) {
    let path = application.persistenceKey
    var customization =
      applicationCustomizations[path]
      ?? ApplicationCustomization(
        name: application.displayName,
        bundleIdentifier: application.bundleIdentifier
      )
    customization.name = application.displayName
    change(&customization)

    var customizations = applicationCustomizations
    customizations[path] = customization
    setApplicationCustomizations(customizations)
  }

  private func persistHotKey(
    _ configuration: HotKeyConfiguration?,
    for action: HotKeyAction
  ) {
    let keys = Key.hotKeyKeys(for: action)

    userDefaults.set(configuration.map { Int($0.keyCode) }, for: keys.code)
    userDefaults.set(configuration.map { Int($0.modifiers) }, for: keys.modifiers)
    userDefaults.set(configuration?.displayName, for: keys.displayName)
  }
}
