import Foundation

enum AppDirectories {
  static func applicationSupport(
    fileManager: FileManager = .default,
    bundleIdentifier: String? = Bundle.main.bundleIdentifier
  ) -> URL? {
    directory(
      for: .applicationSupportDirectory,
      fileManager: fileManager,
      bundleIdentifier: bundleIdentifier
    )
  }

  static func caches(
    fileManager: FileManager = .default,
    bundleIdentifier: String? = Bundle.main.bundleIdentifier
  ) -> URL? {
    directory(
      for: .cachesDirectory,
      fileManager: fileManager,
      bundleIdentifier: bundleIdentifier
    )
  }

  private static func directory(
    for searchPathDirectory: FileManager.SearchPathDirectory,
    fileManager: FileManager,
    bundleIdentifier: String?
  ) -> URL? {
    guard
      let baseURL = fileManager.urls(for: searchPathDirectory, in: .userDomainMask).first
    else { return nil }

    let folderName = bundleIdentifier.flatMap { $0.isEmpty ? nil : $0 } ?? "Conjuror"

    return baseURL.appendingPathComponent(folderName, isDirectory: true)
  }
}
