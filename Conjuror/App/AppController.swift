import AppKit
import Combine

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
  private lazy var settingsStore = SettingsStore()
  private lazy var fileSearchService = SpotlightFileSearchService()
  private lazy var clipboardHistory = ClipboardHistoryStore(
    directoryURL: ClipboardHistoryStore.defaultDirectoryURL(),
    legacyFileURL: ClipboardHistoryStore.legacyFileURL()
  )
  private let clipboardTextRecognizer = ClipboardTextRecognizer()
  private lazy var clipboardMonitor = ClipboardMonitor { [weak self] payload, source in
    guard let self, let item = self.clipboardHistory.record(payload, source: source) else {
      return
    }

    if item.kind == .images, item.ocrText.isEmpty,
      let previewURL = self.clipboardHistory.previewImageURL(for: item)
    {
      self.clipboardTextRecognizer.recognizeText(in: previewURL, for: item.id) {
        [weak self] itemID, recognizedText in
        self?.clipboardHistory.setOCRText(recognizedText, for: itemID)
      }
    }
  }

  private lazy var store = LauncherStore(
    settingsStore: settingsStore,
    onPasteboardChange: { [weak self] changeCount in
      self?.clipboardMonitor.ignore(changeCount: changeCount)
    },
    restoreClipboardItem: { [weak self] item, plainTextOnly in
      self?.clipboardHistory.writeToPasteboard(item, plainTextOnly: plainTextOnly)
    },
    fileSearcher: fileSearchService,
    clipboardHistory: clipboardHistory,
    onEvent: { [weak self] event in
      self?.hideLauncher(restoringFocus: event.restoresPreviousFocus)
    }
  )

  private lazy var currencyRateStore = CurrencyRateStore()
  private lazy var launchAtLoginStore = LaunchAtLoginStore()

  private lazy var hotKeyStore = HotKeyStore(
    settingsStore: settingsStore,
    onHotKeyPressed: { [weak self] target in
      Task { @MainActor [weak self] in
        self?.handleHotKey(target)
      }
    }
  )

  private var statusItem: NSStatusItem?
  private var pauseClipboardMenuItem: NSMenuItem?
  private var launcherWindowController: LauncherWindowController?
  private var settingsWindowController: SettingsWindowController?
  private var cancellables = Set<AnyCancellable>()
  private var volumeObservers = [NSObjectProtocol]()
  private let catalogRefresh = Debouncer(delay: 1)
  private lazy var applicationDirectoryMonitor = ApplicationDirectoryMonitor { [weak self] in
    self?.scheduleCatalogRefresh()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    configureStatusItem()
    hotKeyStore.register()
    observeVolumeChanges()
    applicationDirectoryMonitor.start(directories: ApplicationCatalog.applicationDirectories())
    observeCurrencyRates()
    observeApplicationCatalog()
    observeClipboardHistorySettings()
    observeApplicationActivation()
    currencyRateStore.start()
    store.loadApplications()
  }

  func applicationWillTerminate(_ notification: Notification) {
    applicationDirectoryMonitor.stop()
    clipboardMonitor.stop()
    catalogRefresh.cancel()

    let notificationCenter = NSWorkspace.shared.notificationCenter
    volumeObservers.forEach(notificationCenter.removeObserver)
    volumeObservers.removeAll()
  }

  func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    showLauncher()

    return true
  }

  func toggleLauncher() {
    if launcherWindowController?.isVisible == true {
      hideLauncher(restoringFocus: true)
    } else {
      showLauncher()
    }
  }

  func hideLauncher(restoringFocus: Bool = false) {
    guard let launcherWindowController else {
      return
    }

    self.launcherWindowController = nil
    launcherWindowController.hide(restoringFocus: restoringFocus)
    store.didHide()
  }

  func showLauncher() {
    hotKeyStore.retryFailedRegistrations()
    launcherController().show()
  }

  private func handleHotKey(_ target: HotKeyTarget) {
    switch target {
    case .action(let action):
      handleHotKey(action)
    case .application(let path):
      hideLauncher()
      let shouldFollowCursor = settingsStore.followsActivatedApplicationCursor
      let wasFrontmost =
        NSWorkspace.shared.frontmostApplication?.bundleURL?.canonicalFileURL.path == path
      Task {
        do {
          try await ApplicationActivator().toggle(path: path)
          if shouldFollowCursor, !wasFrontmost {
            CursorFollower.shared.followApplication(atPath: path)
          }
        } catch {
          NSSound.beep()
        }
      }
    }
  }

  private func handleHotKey(_ action: HotKeyAction) {
    // The launcher shortcut retries through showLauncher().
    guard let mode = action.launcherMode else {
      toggleLauncher()

      return
    }

    hotKeyStore.retryFailedRegistrations()
    launcherController().toggle(mode: mode)
  }

  private func launcherController() -> LauncherWindowController {
    if let launcherWindowController {
      return launcherWindowController
    }

    let launcherWindowController = LauncherWindowController(
      store: store,
      settingsStore: settingsStore,
      hotKeyStore: hotKeyStore,
      onHide: { [weak self] restoringFocus in
        self?.hideLauncher(restoringFocus: restoringFocus)
      },
      onOpenSettings: { [weak self] in
        self?.showSettingsFromLauncher()
      }
    )
    self.launcherWindowController = launcherWindowController

    return launcherWindowController
  }

  private func showSettingsFromLauncher() {
    showSettings()
    hideLauncher()
  }

  private func showSettings() {
    if settingsWindowController == nil {
      settingsWindowController = SettingsWindowController(
        store: settingsStore,
        launcherStore: store,
        hotKeyStore: hotKeyStore,
        currencyRateStore: currencyRateStore,
        launchAtLoginStore: launchAtLoginStore,
        onClose: { [weak self] in
          self?.settingsWindowController = nil
        }
      )
    }

    settingsWindowController?.show()
  }

  private func configureStatusItem() {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    if let button = statusItem.button {
      let image = NSImage(resource: .familiarMenu)
      image.accessibilityDescription = "Conjuror"
      button.image = image
      button.toolTip = "Conjuror"
    }

    let menu = NSMenu()
    let pauseClipboardItem = NSMenuItem(
      title: "Pause Clipboard Recording",
      action: #selector(toggleClipboardRecordingPaused),
      keyEquivalent: ""
    )
    pauseClipboardItem.target = self
    menu.addItem(pauseClipboardItem)
    pauseClipboardMenuItem = pauseClipboardItem
    refreshClipboardMenuItem(
      isEnabled: settingsStore.isClipboardHistoryEnabled,
      isPaused: settingsStore.isClipboardRecordingPaused
    )

    let settingsItem = NSMenuItem(
      title: "Settings…",
      action: #selector(showSettingsFromMenu),
      keyEquivalent: ""
    )
    settingsItem.target = self
    menu.addItem(settingsItem)
    menu.addItem(.separator())

    let quitItem = NSMenuItem(
      title: "Quit",
      action: #selector(quitFromMenu),
      keyEquivalent: "q"
    )
    quitItem.keyEquivalentModifierMask = [.command]
    quitItem.target = self
    menu.addItem(quitItem)

    statusItem.menu = menu
    self.statusItem = statusItem
  }

  @objc private func toggleClipboardRecordingPaused() {
    settingsStore.setClipboardRecordingPaused(!settingsStore.isClipboardRecordingPaused)
  }

  private func refreshClipboardMenuItem(isEnabled: Bool, isPaused: Bool) {
    guard let pauseClipboardMenuItem else { return }
    pauseClipboardMenuItem.isHidden = !isEnabled
    pauseClipboardMenuItem.state = isPaused ? .on : .off
  }

  @objc private func showSettingsFromMenu() {
    showSettings()
  }

  @objc private func quitFromMenu() {
    NSApp.terminate(nil)
  }

  private func observeVolumeChanges() {
    let notificationCenter = NSWorkspace.shared.notificationCenter
    let notificationNames: [Notification.Name] = [
      NSWorkspace.didMountNotification,
      NSWorkspace.didUnmountNotification,
    ]

    volumeObservers = notificationNames.map { name in
      notificationCenter.addObserver(
        forName: name,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        Task { @MainActor in
          self?.scheduleCatalogRefresh()
        }
      }
    }
  }

  private func observeCurrencyRates() {
    currencyRateStore.$isEnabled
      .combineLatest(currencyRateStore.$rates)
      .sink { [weak self] isEnabled, rates in
        self?.store.setCurrencyRates(isEnabled ? rates : nil)
      }
      .store(in: &cancellables)
  }

  private func observeApplicationActivation() {
    NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      .sink { [weak self] _ in
        self?.hotKeyStore.retryFailedRegistrations()
      }
      .store(in: &cancellables)
  }

  private func observeApplicationCatalog() {
    store.$applications
      .dropFirst()
      .sink { [weak self] applications in
        guard let self, !applications.isEmpty,
          settingsStore.relocateApplicationCustomizations(installed: applications)
        else { return }

        hotKeyStore.register()
      }
      .store(in: &cancellables)
  }

  private func observeClipboardHistorySettings() {
    Publishers.CombineLatest3(
      settingsStore.$isClipboardHistoryEnabled,
      settingsStore.$clipboardHistoryRetention,
      settingsStore.$isClipboardRecordingPaused
    )
    .sink { [weak self] isEnabled, retention, isPaused in
      guard let self else { return }

      refreshClipboardMenuItem(isEnabled: isEnabled, isPaused: isPaused)

      if isEnabled {
        clipboardMonitor.isPaused = isPaused
        clipboardHistory.setRetention(retention)
        clipboardMonitor.start()
      } else {
        clipboardMonitor.isPaused = false
        clipboardMonitor.stop()
        clipboardHistory.removeAll()
      }
    }
    .store(in: &cancellables)
  }

  private func scheduleCatalogRefresh() {
    catalogRefresh.schedule { [weak self] in
      self?.applicationDirectoryMonitor.start(
        directories: ApplicationCatalog.applicationDirectories()
      )
      self?.store.loadApplications()
    }
  }
}

@MainActor
private final class Debouncer {
  private let delay: TimeInterval
  private var workItem: DispatchWorkItem?

  init(delay: TimeInterval) {
    self.delay = delay
  }

  func schedule(_ action: @escaping @MainActor () -> Void) {
    cancel()
    let workItem = DispatchWorkItem { action() }
    self.workItem = workItem
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
  }

  func cancel() {
    workItem?.cancel()
    workItem = nil
  }
}
