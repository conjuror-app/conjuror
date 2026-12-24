import Carbon.HIToolbox
import Foundation
import Synchronization

@_silgen_name("CopySymbolicHotKeys")
private func carbonCopySymbolicHotKeys(
  _ outHotKeys: UnsafeMutablePointer<Unmanaged<CFArray>?>
)
  -> OSStatus

final class GlobalHotKey {
  private static let signature: OSType = 0x434F_4E4A
  private static let lastIdentifier = Atomic<UInt32>(0)

  private static func isDisabledSymbolicHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
    var arrayRef: Unmanaged<CFArray>?
    guard carbonCopySymbolicHotKeys(&arrayRef) == noErr,
      let array = arrayRef?.takeRetainedValue() as? [[String: Any]]
    else { return false }

    var foundDisabled = false
    for entry in array {
      guard
        let entryCode = entry[kHISymbolicHotKeyCode as String] as? UInt32,
        let entryModifiers = entry[kHISymbolicHotKeyModifiers as String] as? UInt32,
        entryCode == keyCode,
        entryModifiers == modifiers
      else { continue }

      if (entry[kHISymbolicHotKeyEnabled as String] as? Bool) == true {
        return false
      }
      foundDisabled = true
    }

    return foundDisabled
  }

  private var eventHandler: EventHandlerRef?
  private var hotKey: EventHotKeyRef?
  private let handler: () -> Void
  private let identifier = GlobalHotKey.lastIdentifier.add(1, ordering: .relaxed).newValue

  init(
    configuration: HotKeyConfiguration,
    handler: @escaping () -> Void
  ) throws {
    self.handler = handler

    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard),
      eventKind: UInt32(kEventHotKeyPressed)
    )
    let installStatus = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, userData in
        guard let event, let userData else {
          return OSStatus(eventNotHandledErr)
        }

        let globalHotKey = Unmanaged<GlobalHotKey>
          .fromOpaque(userData)
          .takeUnretainedValue()
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
          event,
          EventParamName(kEventParamDirectObject),
          EventParamType(typeEventHotKeyID),
          nil,
          MemoryLayout<EventHotKeyID>.size,
          nil,
          &hotKeyID
        )

        guard status == noErr, hotKeyID.id == globalHotKey.identifier else {
          return OSStatus(eventNotHandledErr)
        }

        globalHotKey.handler()

        return noErr
      },
      1,
      &eventType,
      Unmanaged.passUnretained(self).toOpaque(),
      &eventHandler
    )

    guard installStatus == noErr else {
      throw GlobalHotKeyError.installEventHandler(installStatus)
    }

    let hotKeyID = EventHotKeyID(signature: Self.signature, id: identifier)
    var registrationStatus = RegisterEventHotKey(
      configuration.keyCode,
      configuration.modifiers,
      hotKeyID,
      GetApplicationEventTarget(),
      OptionBits(kEventHotKeyExclusive),
      &hotKey
    )

    if registrationStatus == OSStatus(eventHotKeyExistsErr),
      Self.isDisabledSymbolicHotKey(
        keyCode: configuration.keyCode,
        modifiers: configuration.modifiers
      )
    {
      registrationStatus = RegisterEventHotKey(
        configuration.keyCode,
        configuration.modifiers,
        hotKeyID,
        GetApplicationEventTarget(),
        0,
        &hotKey
      )
    }

    guard registrationStatus == noErr else {
      if let eventHandler {
        RemoveEventHandler(eventHandler)
      }

      eventHandler = nil
      throw GlobalHotKeyError.registerHotKey(
        configuration.displayName,
        registrationStatus
      )
    }
  }

  deinit {
    if let hotKey {
      UnregisterEventHotKey(hotKey)
    }

    if let eventHandler {
      RemoveEventHandler(eventHandler)
    }
  }
}

private enum GlobalHotKeyError: LocalizedError {
  case installEventHandler(OSStatus)
  case registerHotKey(String, OSStatus)

  var errorDescription: String? {
    switch self {
    case let .installEventHandler(status):
      return "Couldn’t install the keyboard event handler (OSStatus \(status))."
    case let .registerHotKey(displayName, status):
      if status == OSStatus(eventHotKeyExistsErr) {
        return "\(displayName) is already in use by another app."
      }
      return "\(displayName) is already in use or unavailable (OSStatus \(status))."
    }
  }
}
