import Foundation

struct AppleShortcut: Codable, Identifiable, Hashable, Sendable {
  let id: String
  let name: String
  let subtitle: String
  let acceptsInput: Bool
  var iconData: Data? = nil

  var persistenceKey: String {
    "shortcut:\(id.lowercased())"
  }
}

extension AppleShortcut: SearchIndexable {
  var searchCandidate: SearchIndex<Self>.Candidate {
    SearchIndex.Candidate(
      item: self,
      name: name,
      secondaryText: subtitle,
      recencyKey: persistenceKey,
      stableKey: id
    )
  }
}
