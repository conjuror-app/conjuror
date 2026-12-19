enum ApplicationSearchResult: Identifiable {
  case application(InstalledApplication)
  case systemCommand(SystemCommand)

  var id: LauncherResultID {
    switch self {
    case .application(let application): .application(application.id)
    case .systemCommand(let command): .systemCommand(command.id)
    }
  }

  var application: InstalledApplication? {
    if case .application(let application) = self { application } else { nil }
  }
}

extension ApplicationSearchResult: SearchIndexable {
  var searchCandidate: SearchCandidate {
    switch self {
    case .application(let application):
      application.searchCandidate
    case .systemCommand(let command):
      command.searchCandidate
    }
  }
}
