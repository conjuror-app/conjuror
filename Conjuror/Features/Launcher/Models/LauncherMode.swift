enum LauncherMode: Equatable, Sendable {
  case applications
  case clipboard
  case emoji
  case files
  case running
  case shortcuts
  case systemCommands

  static func requested(byPrefix prefix: Character) -> Self? {
    switch prefix {
    case ";": .applications
    case ">": .shortcuts
    case ":": .emoji
    case "#": .clipboard
    case "/": .files
    case "!": .systemCommands
    case "@": .running
    default: nil
    }
  }

  var next: Self {
    switch self {
    case .applications: .shortcuts
    case .shortcuts: .emoji
    case .emoji: .clipboard
    case .clipboard: .files
    case .files: .running
    case .running: .systemCommands
    case .systemCommands: .applications
    }
  }

  var previous: Self {
    switch self {
    case .applications: .systemCommands
    case .shortcuts: .applications
    case .emoji: .shortcuts
    case .clipboard: .emoji
    case .files: .clipboard
    case .running: .files
    case .systemCommands: .running
    }
  }

  var allowsHorizontalNavigation: Bool { self == .emoji }

  var help: String {
    switch self {
    case .applications: "Application search mode"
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
    case .applications: "Search apps and links…"
    case .clipboard: "Search clipboard history…"
    case .emoji: "Search emoji…"
    case .files: "Search files and folders…"
    case .running: "Search running apps…"
    case .shortcuts: "Search shortcuts…"
    case .systemCommands: "Search system commands…"
    }
  }

  var actionTitle: String {
    switch self {
    case .applications: "Launch application"
    case .clipboard: "Paste"
    case .emoji: "Paste emoji"
    case .files: "Open item"
    case .running: "Switch to app"
    case .shortcuts: "Run shortcut"
    case .systemCommands: "Run command"
    }
  }

  var displayName: String {
    switch self {
    case .applications: "Apps"
    case .clipboard: "Clipboard"
    case .emoji: "Emoji"
    case .files: "Files"
    case .running: "Running"
    case .shortcuts: "Shortcuts"
    case .systemCommands: "System"
    }
  }
}
