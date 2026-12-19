enum LauncherMode: CaseIterable, Hashable, Sendable {
  case applications
  case chat
  case clipboard
  case emoji
  case files
  case running
  case shortcuts
  case systemCommands

  var prefix: Character {
    switch self {
    case .applications: ";"
    case .shortcuts: ">"
    case .emoji: ":"
    case .chat: "?"
    case .clipboard: "#"
    case .files: "/"
    case .systemCommands: "!"
    case .running: "@"
    }
  }

  static func requested(byPrefix prefix: Character) -> Self? {
    allCases.first { $0.prefix == prefix }
  }

  static let reservedPrefixes = allCases.map { String($0.prefix) }.joined(separator: ", ")

  private static let cycleOrder: [Self] = [
    .applications,
    .shortcuts,
    .emoji,
    .clipboard,
    .files,
    .running,
    .systemCommands,
    .chat,
  ]

  var next: Self {
    stepped(by: 1)
  }

  var previous: Self {
    stepped(by: -1)
  }

  private func stepped(by offset: Int) -> Self {
    guard let index = Self.cycleOrder.firstIndex(of: self) else { return .applications }
    let count = Self.cycleOrder.count
    return Self.cycleOrder[(index + offset + count) % count]
  }

  var allowsHorizontalNavigation: Bool { self == .emoji }

  var help: String {
    switch self {
    case .applications: "Application search mode"
    case .chat: "On-device chat"
    case .clipboard: "Clipboard history mode"
    case .emoji: "Emoji search mode"
    case .files: "File and folder search mode"
    case .running: "Running apps mode"
    case .shortcuts: "Apple Shortcuts search mode"
    case .systemCommands: "System commands search mode"
    }
  }

  var placeholder: String {
    switch self {
    case .applications: "Search apps…"
    case .chat: "Ask a question…"
    case .clipboard: "Search clipboard history…"
    case .emoji: "Search emoji…"
    case .files: "Search files and folders…"
    case .running: "Search running apps…"
    case .shortcuts: "Search shortcuts…"
    case .systemCommands: "Search system commands…"
    }
  }

  var displayName: String {
    switch self {
    case .applications: "Apps"
    case .chat: "Chat"
    case .clipboard: "Clipboard"
    case .emoji: "Emoji"
    case .files: "Files"
    case .running: "Running"
    case .shortcuts: "Shortcuts"
    case .systemCommands: "System"
    }
  }
}
