import Foundation

struct SearchCandidate {
  let name: String
  let secondaryText: String
  let recencyKey: String
  let fallbackRecencyKey: String?
  let stableKey: String

  init(
    name: String,
    secondaryText: String = "",
    recencyKey: String,
    fallbackRecencyKey: String? = nil,
    stableKey: String
  ) {
    self.name = name
    self.secondaryText = secondaryText
    self.recencyKey = recencyKey
    self.fallbackRecencyKey = fallbackRecencyKey
    self.stableKey = stableKey
  }
}

struct SearchIndex<Item> {
  private static func rankOrder(
    _ lhs: RankedCandidate,
    _ rhs: RankedCandidate
  ) -> Bool {
    let lhsIsExact = lhs.rank.category <= 0
    let rhsIsExact = rhs.rank.category <= 0

    if lhsIsExact || rhsIsExact {
      if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
    } else if lhs.isLearned != rhs.isLearned {
      return lhs.isLearned
    } else if lhs.rank != rhs.rank {
      return lhs.rank < rhs.rank
    }

    if lhs.lastUse != rhs.lastUse {
      return (lhs.lastUse ?? .distantPast) > (rhs.lastUse ?? .distantPast)
    }

    if lhs.candidate.name.normalized != rhs.candidate.name.normalized {
      return lhs.candidate.name.normalized < rhs.candidate.name.normalized
    }

    return lhs.candidate.stableKey < rhs.candidate.stableKey
  }

  private static func aliasRank(for normalizedAlias: String, query: SearchQuery) -> SearchMatchRank?
  {
    guard !query.normalized.isEmpty else { return nil }

    if normalizedAlias == query.normalized { return .alias }

    if normalizedAlias.hasPrefix(query.normalized) { return SearchMatchRank(category: 1) }

    return nil
  }

  private let items: [Item]
  private let candidates: [SearchableCandidate]

  init(_ items: [Item], aliases: [String: String] = [:]) where Item: SearchIndexable {
    self.items = items
    candidates = items.enumerated().map { index, item in
      let candidate = item.searchCandidate
      return SearchableCandidate(
        itemIndex: index,
        name: SearchableName(candidate.name),
        normalizedSecondaryText: SearchText.normalized(candidate.secondaryText),
        normalizedAlias: aliases[candidate.recencyKey].map(SearchText.normalized),
        recencyKey: candidate.recencyKey,
        fallbackRecencyKey: candidate.fallbackRecencyKey,
        stableKey: candidate.stableKey
      )
    }
  }

  func ranked(
    query: String,
    recency: [String: Date],
    learnedKey: String? = nil,
    maximumCategory: Int? = nil
  ) -> [Item] {
    let query = SearchQuery(query)
    let activeLearnedKey = query.normalized.isEmpty ? nil : learnedKey

    return candidates.compactMap { candidate -> RankedCandidate? in
      let nameRank = candidate.name.matchRank(
        for: query,
        normalizedSecondaryText: candidate.normalizedSecondaryText
      )
      let aliasRank = candidate.normalizedAlias.flatMap { Self.aliasRank(for: $0, query: query) }

      guard let rank = [nameRank, aliasRank].compactMap({ $0 }).min(),
        rank.category <= maximumCategory ?? .max
      else { return nil }

      let isLearned =
        activeLearnedKey != nil
        && (candidate.recencyKey == activeLearnedKey
          || candidate.fallbackRecencyKey == activeLearnedKey)

      return RankedCandidate(
        candidate: candidate,
        rank: rank,
        isLearned: isLearned,
        lastUse: recency[candidate.recencyKey]
          ?? candidate.fallbackRecencyKey.flatMap { recency[$0] }
      )
    }
    .sorted(by: Self.rankOrder)
    .map { items[$0.candidate.itemIndex] }
  }
}

private extension SearchIndex {
  struct SearchableCandidate {
    let itemIndex: Int
    let name: SearchableName
    let normalizedSecondaryText: String
    let normalizedAlias: String?
    let recencyKey: String
    let fallbackRecencyKey: String?
    let stableKey: String
  }

  struct RankedCandidate {
    let candidate: SearchableCandidate
    let rank: SearchMatchRank
    let isLearned: Bool
    let lastUse: Date?
  }
}

protocol SearchIndexable {
  var searchCandidate: SearchCandidate { get }
}

struct SearchableName {
  let normalized: String
  let tokens: [String]
  let compact: String
  let acronym: String
  private let fuzzyTarget: FuzzyTarget

  init(_ name: String) {
    normalized = SearchText.normalized(name)
    tokens = SearchText.tokens(in: normalized)
    compact = tokens.joined()
    acronym = String(tokens.compactMap(\.first))
    fuzzyTarget = FuzzyTarget(name)
  }

  func matchRank(
    for query: SearchQuery,
    normalizedSecondaryText: String = ""
  ) -> SearchMatchRank? {
    guard !query.normalized.isEmpty else { return SearchMatchRank(category: 6) }

    if normalized == query.normalized { return SearchMatchRank(category: 0) }

    if normalized.hasPrefix(query.normalized) { return SearchMatchRank(category: 1) }

    if !query.tokens.isEmpty,
      query.tokens.allSatisfy({ token in
        tokens.contains(where: { $0.hasPrefix(token) })
      })
    {
      return SearchMatchRank(category: 2)
    }

    if !query.compact.isEmpty, acronym.hasPrefix(query.compact) {
      return SearchMatchRank(category: 3)
    }

    if normalized.contains(query.normalized)
      || compact.contains(query.compact)
      || normalizedSecondaryText.contains(query.normalized)
    {
      return SearchMatchRank(category: 4)
    }

    if let score = fuzzyTarget.score(for: query.compact) {
      return SearchMatchRank(category: 5, score: -score)
    }

    if let score = SearchText.fuzzyScore(of: query.compact, in: compact) {
      return SearchMatchRank(category: 5, score: -score)
    }

    return nil
  }
}

private struct FuzzyTarget {
  private let scalars: [UInt32]
  private let bonuses: [Int]

  init(_ text: String) {
    var scalars = [UInt32]()
    var bonuses = [Int]()
    var previousClass = FuzzyCharacterClass.white

    for character in text {
      let characterClass = FuzzyCharacterClass(character)
      let bonus = FuzzyCharacterClass.bonus(before: previousClass, current: characterClass)
      let folded = String(character)
        .folding(
          options: [.caseInsensitive, .diacriticInsensitive],
          locale: Locale(identifier: "en_US_POSIX")
        )
        .lowercased()

      for scalar in folded.unicodeScalars {
        scalars.append(scalar.value)
        bonuses.append(bonus)
      }

      previousClass = characterClass
    }

    self.scalars = scalars
    self.bonuses = bonuses
  }

  func score(for normalizedQuery: String) -> Int? {
    SearchText.fuzzyScore(
      queryScalars: normalizedQuery.unicodeScalars.map(\.value),
      targetScalars: scalars,
      bonuses: bonuses
    )
  }
}

private enum FuzzyCharacterClass {
  case white
  case nonWord
  case delimiter
  case lower
  case upper
  case letter
  case number

  init(_ character: Character) {
    guard let scalar = character.unicodeScalars.first else {
      self = .nonWord
      return
    }

    let value = scalar.value
    if value >= 0x61 && value <= 0x7A {
      self = .lower
    } else if value >= 0x41 && value <= 0x5A {
      self = .upper
    } else if value >= 0x30 && value <= 0x39 {
      self = .number
    } else if character.isWhitespace {
      self = .white
    } else if "/,:;|".contains(character) {
      self = .delimiter
    } else if value < 0xC0 {
      self = .nonWord
    } else {
      self = .letter
    }
  }

  static func bonus(before: Self, current: Self) -> Int {
    let isWord = current != .white && current != .nonWord && current != .delimiter
    if isWord {
      switch before {
      case .white: return 10
      case .delimiter: return 9
      case .nonWord: return 8
      default: break
      }
    }

    if (before == .lower && current == .upper) || (before != .number && current == .number) {
      return 5
    }

    switch current {
    case .white: return 10
    case .nonWord: return 8
    default: return 0
    }
  }
}

enum SearchText {
  private static let matchScore = 16
  private static let gapStartPenalty = 3
  private static let gapExtensionPenalty = 1
  private static let boundaryBonus = 8
  private static let consecutiveBonus = 4

  static func normalized(_ value: String) -> String {
    value
      .folding(
        options: [.caseInsensitive, .diacriticInsensitive],
        locale: Locale(identifier: "en_US_POSIX")
      )
      .lowercased()
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
  }

  static func tokens(in value: String) -> [String] {
    value.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
  }

  static func fuzzyScore(of query: String, in target: String) -> Int? {
    FuzzyTarget(target).score(for: normalized(query))
  }

  fileprivate static func fuzzyScore(
    queryScalars: [UInt32],
    targetScalars: [UInt32],
    bonuses: [Int]
  ) -> Int? {
    let targetCount = min(targetScalars.count, bonuses.count)
    guard !queryScalars.isEmpty, targetCount >= queryScalars.count else { return nil }

    var firstMatchIndex = targetCount
    var queryPosition = 0

    for targetIndex in 0..<targetCount {
      if queryPosition < queryScalars.count,
        targetScalars[targetIndex] == queryScalars[queryPosition]
      {
        if queryPosition == 0 { firstMatchIndex = targetIndex }
        queryPosition += 1
      }
    }

    guard queryPosition == queryScalars.count else { return nil }

    var row = Array(repeating: DPCell(), count: targetCount)

    for index in firstMatchIndex..<targetCount where targetScalars[index] == queryScalars[0] {
      row[index] = DPCell(
        score: bonuses[index] * 2 + matchScore,
        bonus: bonuses[index],
        isLive: true
      )
    }

    for queryIndex in 1..<queryScalars.count {
      var gap = 0
      var lastScore = 0
      var previousCell = DPCell()
      var hasStarted = false

      for index in 0..<targetCount {
        let old = row[index]
        var next = DPCell()

        if index > 0, hasStarted, targetScalars[index] == queryScalars[queryIndex] {
          next = step(gap: gap, bonus: bonuses[index], previous: previousCell)
        }

        row[index] = next
        gap = max(max(lastScore - gapStartPenalty, 0), max(gap - gapExtensionPenalty, 0))
        if old.isLive { hasStarted = true }
        lastScore = old.score
        previousCell = old
      }
    }

    var best = 0
    for cell in row where cell.isLive {
      best = max(best, cell.score)
    }

    return best > 0 ? best : nil
  }

  private static func step(gap: Int, bonus: Int, previous: DPCell) -> DPCell {
    if !previous.isLive {
      return DPCell(score: gap + bonus + matchScore, bonus: bonus, isLive: true)
    }

    var run = max(previous.bonus, consecutiveBonus)
    if bonus >= boundaryBonus, bonus > run {
      run = bonus
    }

    let joined = previous.score + max(run, bonus)
    let skipped = gap + bonus

    if joined > skipped {
      return DPCell(score: joined + matchScore, bonus: run, isLive: true)
    }

    return DPCell(score: skipped + matchScore, bonus: bonus, isLive: true)
  }
}

private extension SearchText {
  struct DPCell {
    var score = 0
    var bonus = 0
    var isLive = false
  }
}

struct SearchQuery {
  let normalized: String
  let tokens: [String]
  let compact: String

  init(_ value: String) {
    normalized = SearchText.normalized(value)
    tokens = SearchText.tokens(in: normalized)
    compact = tokens.joined()
  }
}

struct SearchMatchRank: Equatable, Comparable {
  static let unmatched = SearchMatchRank(category: .max)
  static let alias = SearchMatchRank(category: -1)

  static func < (lhs: SearchMatchRank, rhs: SearchMatchRank) -> Bool {
    lhs.category == rhs.category ? lhs.score < rhs.score : lhs.category < rhs.category
  }

  let category: Int
  var score = 0
}
