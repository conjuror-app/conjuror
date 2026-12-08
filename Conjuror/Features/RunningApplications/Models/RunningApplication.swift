import AppKit
import Foundation

struct RunningApplication: Identifiable, Equatable {
  let processIdentifier: pid_t
  let displayName: String
  let bundleIdentifier: String?
  let bundleURL: URL?
  let isHidden: Bool

  @MainActor
  var icon: NSImage {
    bundleURL.map(ApplicationIconCache.shared.icon(for:))
      ?? NSWorkspace.shared.icon(for: .applicationBundle)
  }

  var id: pid_t {
    processIdentifier
  }

  var isFinder: Bool {
    bundleIdentifier == "com.apple.finder"
  }
}

extension RunningApplication: SearchIndexable {
  var searchCandidate: SearchIndex<Self>.Candidate {
    SearchIndex.Candidate(
      item: self,
      name: displayName,
      secondaryText: bundleIdentifier ?? "",
      recencyKey: "",
      stableKey: String(processIdentifier)
    )
  }
}
