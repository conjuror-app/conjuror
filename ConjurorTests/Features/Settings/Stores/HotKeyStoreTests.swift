import Foundation
import Testing

@testable import Conjuror

@MainActor
@Suite("Hot Key Store")
struct HotKeyStoreTests {
  private let assignedActionCount = HotKeyAction.allCases.count {
    $0.initialConfiguration != nil
  }

  @Test("Registration failures are published and successful retries clear them")
  func testRegistrationRetry() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    var shouldFail = true
    var configurations = [HotKeyConfiguration]()
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        configurations.append(configuration)

        if shouldFail {
          throw RegistrationError.unavailable
        }

        return RegistrationToken()
      }
    )

    store.register()
    #expect(store.registrationErrorMessage == "Shortcut unavailable")

    shouldFail = false
    #expect(store.updateConfiguration(.defaultValue) == nil)
    #expect(configurations.first == .defaultValue)
    #expect(configurations.last == .defaultValue)

    // Fixing the launcher shortcut doesn't hide the other shortcuts that are still unregistered.
    #expect(store.registrationErrorMessage == "Shortcut unavailable")

    store.retryFailedRegistrations()
    #expect(store.registrationErrorMessage == nil)
  }

  @Test("Rejected replacements do not persist configuration")
  func testRejectedReplacement() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    let replacement = HotKeyConfiguration(
      keyCode: 1,
      modifiers: 2,
      displayName: "⌘ S"
    )
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        if configuration == replacement {
          throw RegistrationError.unavailable
        }

        return RegistrationToken()
      }
    )

    store.register()
    let errorMessage = store.updateConfiguration(replacement)

    #expect(errorMessage == "Shortcut unavailable")
    #expect(settingsStore.hotKeyConfiguration == .defaultValue)
    #expect(store.registrationErrorMessage == nil)
  }

  @Test("Recording temporarily unregisters and restores the shortcuts")
  func testRecordingRestoresShortcuts() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setClipboardHistoryEnabled(true)
    var registrationCount = 0
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { _, _ in
        registrationCount += 1

        return RegistrationToken()
      }
    )

    store.register()
    store.setShortcutRecording(true)
    store.setShortcutRecording(false)

    #expect(registrationCount == assignedActionCount * 2)
    #expect(store.registrationErrorMessage == nil)
  }

  @Test("Retrying registers only missing shortcuts, and not while recording")
  func testRetryFailedRegistrations() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setHotKeyConfiguration(.functionKey, for: .emoji)
    var isFunctionKeyAvailable = false
    var registered = [HotKeyConfiguration]()
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        if configuration.isFunctionKey, !isFunctionKeyAvailable {
          throw RegistrationError.unavailable
        }

        registered.append(configuration)

        return RegistrationToken()
      }
    )

    store.register()
    #expect(store.registrationErrorMessage == "Shortcut unavailable")

    isFunctionKeyAvailable = true
    store.setShortcutRecording(true)
    registered.removeAll()
    store.retryFailedRegistrations()
    #expect(registered.isEmpty)

    store.setShortcutRecording(false)
    isFunctionKeyAvailable = false
    store.register()
    isFunctionKeyAvailable = true
    registered.removeAll()
    store.retryFailedRegistrations()
    #expect(registered == [.functionKey])
    #expect(store.registrationErrorMessage == nil)

    registered.removeAll()
    store.retryFailedRegistrations()
    #expect(registered.isEmpty)
  }

  @Test("A rejected replacement restores the previous shortcut and its error state")
  func testRejectedReplacementRestoresErrorState() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setHotKeyConfiguration(.functionKey, for: .emoji)
    let replacement = HotKeyConfiguration(keyCode: 1, modifiers: 2, displayName: "⌘ S")
    var isFunctionKeyAvailable = false
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        if configuration == replacement
          || (configuration.isFunctionKey && !isFunctionKeyAvailable)
        {
          throw RegistrationError.unavailable
        }

        return RegistrationToken()
      }
    )

    store.register()
    #expect(store.registrationErrorMessage == "Shortcut unavailable")

    isFunctionKeyAvailable = true
    #expect(store.updateConfiguration(replacement, for: .emoji) == "Shortcut unavailable")
    #expect(settingsStore.hotKeyConfiguration(for: .emoji) == .functionKey)
    #expect(store.registrationErrorMessage == nil)
  }

  @Test("A failed restore after a rejected replacement publishes the restore error")
  func testFailedRestorePublishesError() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    let existing = HotKeyAction.emoji.defaultConfiguration
    let replacement = HotKeyConfiguration(keyCode: 1, modifiers: 2, displayName: "⌘ S")
    var isExistingAvailable = true
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        if configuration == replacement {
          throw RegistrationError.unavailable
        }

        if configuration == existing, !isExistingAvailable {
          throw RegistrationError.restoreFailed
        }

        return RegistrationToken()
      }
    )

    store.register()
    #expect(store.registrationErrorMessage == nil)

    isExistingAvailable = false
    #expect(store.updateConfiguration(replacement, for: .emoji) == "Shortcut unavailable")
    #expect(settingsStore.hotKeyConfiguration(for: .emoji) == existing)
    #expect(store.registrationErrorMessage == "Restore failed")
  }

  @Test("Clipboard history's shortcut is registered only while history is on")
  func testClipboardShortcutFollowsSetting() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    var registered = [HotKeyConfiguration]()
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        registered.append(configuration)

        return RegistrationToken()
      }
    )
    let clipboardShortcut = HotKeyAction.clipboard.defaultConfiguration

    store.register()
    #expect(!registered.contains(clipboardShortcut))

    settingsStore.setClipboardHistoryEnabled(true)
    store.register()
    #expect(registered.contains(clipboardShortcut))
  }

  @Test("Emoji, Files, and Shortcuts hot keys are registered only while their modes are on")
  func testModeShortcutsFollowSettings() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setEmojiModeEnabled(false)
    settingsStore.setFilesModuleEnabled(false)
    settingsStore.setShortcutsModeEnabled(false)
    var registered = [HotKeyConfiguration]()
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        registered.append(configuration)

        return RegistrationToken()
      }
    )
    let emojiShortcut = HotKeyAction.emoji.defaultConfiguration
    let filesShortcut = HotKeyAction.files.defaultConfiguration
    let shortcutsShortcut = HotKeyAction.shortcuts.defaultConfiguration

    store.register()
    #expect(!registered.contains(emojiShortcut))
    #expect(!registered.contains(filesShortcut))
    #expect(!registered.contains(shortcutsShortcut))

    settingsStore.setEmojiModeEnabled(true)
    settingsStore.setFilesModuleEnabled(true)
    settingsStore.setShortcutsModeEnabled(true)
    store.register()
    #expect(registered.contains(emojiShortcut))
    #expect(registered.contains(filesShortcut))
    #expect(registered.contains(shortcutsShortcut))
    #expect(settingsStore.hotKeyConfiguration(for: .emoji) == emojiShortcut)
  }

  @Test("Turning a mode off releases its hot key, and turning it on registers it again")
  func testModeShortcutReleasesWhenTurnedOff() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    let emojiShortcut = HotKeyAction.emoji.defaultConfiguration
    weak var emojiRegistration: RegistrationToken?
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        let token = RegistrationToken()
        if configuration == emojiShortcut { emojiRegistration = token }

        return token
      }
    )

    store.register()
    #expect(emojiRegistration != nil)

    settingsStore.setEmojiModeEnabled(false)
    store.register()
    #expect(emojiRegistration == nil)

    settingsStore.setEmojiModeEnabled(true)
    store.register()
    #expect(emojiRegistration != nil)
  }

  @Test("A mode keeps its keys while it's off, so turning it on takes nothing from an app")
  func testModeShortcutReservedWhileOff() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setEmojiModeEnabled(false)
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { _, _ in RegistrationToken() }
    )
    let notes = application("Notes")
    let emojiShortcut = HotKeyAction.emoji.defaultConfiguration
    store.register()

    #expect(
      store.updateHotKey(emojiShortcut, for: notes)
        == "That shortcut is already used by Emoji mode, which is turned off."
    )
    #expect(
      store.updateConfiguration(emojiShortcut, for: .launcher)
        == "That shortcut is already used by Emoji mode, which is turned off."
    )
    #expect(settingsStore.applicationCustomizations[notes.persistenceKey] == nil)
    #expect(settingsStore.hotKeyConfiguration == .defaultValue)
  }

  @Test("Changing a shortcut while recording restores every shortcut")
  func testRecordingReplacement() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    settingsStore.setClipboardHistoryEnabled(true)
    var configurations = [HotKeyConfiguration]()
    let replacement = HotKeyConfiguration(
      keyCode: 1,
      modifiers: 2,
      displayName: "⌘ S"
    )
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        configurations.append(configuration)

        return RegistrationToken()
      }
    )

    store.register()
    store.setShortcutRecording(true)
    #expect(store.updateConfiguration(replacement) == nil)
    store.setShortcutRecording(false)

    #expect(configurations.suffix(assignedActionCount).contains(replacement))
    #expect(configurations.count == assignedActionCount * 2 + 1)
    #expect(store.registrationErrorMessage == nil)
  }

  @Test("App hotkeys can't reuse the launcher's or another app's keys")
  func testApplicationHotKeyConflicts() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { _, _ in RegistrationToken() }
    )
    let code = application("Visual Studio Code")
    let notes = application("Notes")
    let hotKey = HotKeyConfiguration(keyCode: 9, modifiers: 2_048, displayName: "⌥ V")
    store.register()

    #expect(
      store.updateHotKey(.defaultValue, for: code)
        == "That shortcut is already used by the launcher."
    )
    #expect(store.updateHotKey(hotKey, for: code) == nil)
    #expect(
      store.updateHotKey(hotKey, for: notes)
        == "That shortcut is already used by Visual Studio Code."
    )
    #expect(
      store.updateConfiguration(hotKey, for: .launcher)
        == "That shortcut is already used by Visual Studio Code."
    )
    #expect(settingsStore.applicationCustomizations[notes.persistenceKey] == nil)
    #expect(settingsStore.hotKeyConfiguration == .defaultValue)
  }

  @Test("An unavailable app hotkey doesn't stop the launcher hotkey registering")
  func testPartialRegistration() {
    let userDefaults = makeTestUserDefaults()
    let settingsStore = SettingsStore(userDefaults: userDefaults)
    let code = application("Visual Studio Code")
    let hotKey = HotKeyConfiguration(keyCode: 9, modifiers: 2_048, displayName: "⌥ V")
    settingsStore.setApplicationHotKey(hotKey, for: code)
    var registered = [HotKeyConfiguration]()
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { _ in },
      registrationFactory: { configuration, _ in
        if configuration == hotKey { throw RegistrationError.unavailable }

        registered.append(configuration)

        return RegistrationToken()
      }
    )

    store.register()

    #expect(registered.contains(.defaultValue))
    #expect(store.registrationErrorMessage == "Shortcut unavailable")
  }

  @Test("App hotkeys report their app when pressed and release when cleared")
  func testApplicationHotKeyLifecycle() {
    let settingsStore = SettingsStore(userDefaults: makeTestUserDefaults())
    let code = application("Visual Studio Code")
    let hotKey = HotKeyConfiguration(keyCode: 9, modifiers: 2_048, displayName: "⌥ V")
    var handlers = [(configuration: HotKeyConfiguration, handler: () -> Void)]()
    var pressed = [HotKeyTarget]()
    weak var appRegistration: RegistrationToken?
    let store = HotKeyStore(
      settingsStore: settingsStore,
      onHotKeyPressed: { pressed.append($0) },
      registrationFactory: { configuration, handler in
        handlers.append((configuration, handler))
        let token = RegistrationToken()
        if configuration == hotKey { appRegistration = token }

        return token
      }
    )
    store.register()

    #expect(store.updateHotKey(hotKey, for: code) == nil)
    handlers.last { $0.configuration == hotKey }?.handler()
    #expect(pressed == [.application(path: code.persistenceKey)])
    #expect(appRegistration != nil)

    store.removeApplicationCustomization(at: code.persistenceKey)
    #expect(appRegistration == nil)
    #expect(settingsStore.applicationCustomizations.isEmpty)
  }

  private func application(_ name: String) -> InstalledApplication {
    InstalledApplication(
      displayName: name,
      bundleIdentifier: "dev.example.\(name)",
      url: URL(fileURLWithPath: "/Applications/\(name).app")
    )
  }
}

private final class RegistrationToken {}

private enum RegistrationError: LocalizedError {
  case unavailable
  case restoreFailed

  var errorDescription: String? {
    switch self {
    case .unavailable: "Shortcut unavailable"
    case .restoreFailed: "Restore failed"
    }
  }
}
