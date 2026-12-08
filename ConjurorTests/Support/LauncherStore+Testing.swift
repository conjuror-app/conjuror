@testable import Conjuror

extension LauncherStore {
  var filteredApplications: [InstalledApplication] {
    filteredResults.compactMap(\.application)
  }
}
