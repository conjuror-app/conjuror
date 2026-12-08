import AppKit
import Foundation

struct InstalledApplication: Identifiable {
  enum LaunchTarget: Equatable {
    case application
    case systemSettings(URL)
  }

  let displayName: String
  let bundleIdentifier: String?
  let url: URL
  let launchTarget: LaunchTarget

  @MainActor
  var icon: NSImage {
    ApplicationIconCache.shared.icon(for: url)
  }

  var id: String {
    persistenceKey
  }

  var persistenceKey: String {
    switch launchTarget {
    case .application:
      url.canonicalFileURL.path
    case .systemSettings(let url):
      url.absoluteString.lowercased()
    }
  }

  var isSystemSettingsItem: Bool {
    if case .systemSettings = launchTarget { true } else { false }
  }

  init(
    displayName: String,
    bundleIdentifier: String?,
    url: URL,
    launchTarget: LaunchTarget = .application
  ) {
    self.displayName = displayName
    self.bundleIdentifier = bundleIdentifier
    self.url = url
    self.launchTarget = launchTarget
  }
}

extension InstalledApplication: Equatable {
  static func == (lhs: InstalledApplication, rhs: InstalledApplication) -> Bool {
    lhs.persistenceKey == rhs.persistenceKey
  }
}

extension InstalledApplication: Hashable {
  func hash(into hasher: inout Hasher) {
    hasher.combine(persistenceKey)
  }
}

extension URL {
  var canonicalFileURL: URL {
    standardizedFileURL.resolvingSymlinksInPath()
  }
}

extension InstalledApplication: SearchIndexable {
  var searchCandidate: SearchIndex<Self>.Candidate {
    SearchIndex.Candidate(
      item: self,
      name: displayName,
      secondaryText: bundleIdentifier ?? "",
      recencyKey: persistenceKey,
      fallbackRecencyKey: isSystemSettingsItem ? nil : bundleIdentifier?.lowercased(),
      stableKey: url.path
    )
  }
}
