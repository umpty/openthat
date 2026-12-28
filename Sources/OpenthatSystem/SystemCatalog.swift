package import Foundation
package import OpenthatCore
package import OpenthatInterface

/// Reads the applications and the panes of System Settings from the disk.
package final class SystemCatalog: Catalog {
  package struct Places: Sendable {
    package let applications: [URL]
    /// Programs that stand in a folder with other things.
    package let single: [URL]
    package let panes: URL

    package init(applications: [URL], single: [URL], panes: URL) {
      self.applications = applications
      self.single = single
      self.panes = panes
    }

    package static let mac = Places(
      applications: [
        URL(filePath: "/Applications"), URL(filePath: "/System/Applications"),
        URL.homeDirectory.appending(path: "Applications"),
        URL(filePath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications"),
        URL(filePath: "/System/Library/CoreServices/Applications"),
      ],
      single: [URL(filePath: "/System/Library/CoreServices/Finder.app")],
      panes: URL(filePath: "/System/Library/ExtensionKit/Extensions"))
  }

  /// How far below a folder applications are looked for, such as in Utilities.
  private nonisolated static let deepest = 3
  private nonisolated static let most = 5000

  private let places: Places
  private var panes: [Entry] = []

  package init(places: Places = .mac) { self.places = places }

  package func entries(remembered paths: [String]) async -> [Entry] {
    // The panes only change with macOS.
    if panes.isEmpty {
      panes = await Self.panes(in: places.panes, languages: Locale.preferredLanguages)
    }
    let found = await Self.applications(in: places)
    return found + panes + (await Self.files(at: paths))
  }

  @concurrent
  private nonisolated static func applications(in places: Places) async -> [Entry] {
    var found: [URL] = places.single.filter { (try? $0.checkResourceIsReachable()) == true }
    for folder in places.applications { collect(folder, depth: 0, into: &found) }
    var seen: Set<String> = []
    let entries = found.prefix(most).compactMap { url -> Entry? in
      guard seen.insert(url.resolvingSymlinksInPath().path).inserted else { return nil }
      return application(at: url)
    }
    let count = Dictionary(grouping: entries, by: \.title).mapValues(\.count)
    return entries.map { count[$0.title] == 1 ? $0 : application(at: $0.url, isTwin: true) ?? $0 }
  }

  private nonisolated static func collect(_ folder: URL, depth: Int, into found: inout [URL]) {
    guard depth < deepest, found.count < most else { return }
    let contents =
      (try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
        options: .skipsHiddenFiles)) ?? []
    for url in contents {
      if url.pathExtension.lowercased() == "app" {
        found.append(url)
      } else if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
        values.isDirectory == true, values.isPackage != true
      {
        collect(url, depth: depth + 1, into: &found)
      }
    }
  }

  /// An application by the name that it has on this Mac.
  package nonisolated static func application(at url: URL, isTwin: Bool = false) -> Entry? {
    let file = url.deletingPathExtension().lastPathComponent
    let shown = (try? url.resourceValues(forKeys: [.localizedNameKey]))?.localizedName ?? file
    let title = Shown.line(shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown)
    guard !title.isEmpty else { return nil }
    let information = plist(url.appending(path: "Contents/Info.plist"))
    let others = ["CFBundleDisplayName", "CFBundleName"].compactMap { information?[$0] as? String }
    // Two with the same name are told apart by where they are.
    let detail = isTwin ? Shown.line(url.path) : "Application"
    return Entry(
      id: "application:\(url.path)", kind: .application, title: title, detail: detail,
      url: url, otherNames: [file] + others)
  }

  private nonisolated static func plist(_ file: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: file) else { return nil }
    // SAFETY: no pointer is handed over.
    return unsafe (try? PropertyListSerialization.propertyList(from: data, format: nil))
      as? [String: Any]
  }

  /// Panes that are only there for some hardware or accounts, or never have a place of their own.
  private nonisolated static let left: Set<String> = [
    "com.apple.CD-DVD-Settings.extension", "com.apple.ClassKit-Settings.extension",
    "com.apple.Classroom-Settings.extension",
    "com.apple.FollowUpSettings.FollowUpSettingsExtension",
    "com.apple.HeadphoneSettings", "com.apple.Game-Controller-Settings.extension",
  ]
  /// Names that macOS puts together itself.
  private nonisolated static let names = [
    "com.apple.Battery-Settings.extension": "Battery",
    "com.apple.systempreferences.AppleIDSettings": "Apple Account",
  ]
  private nonisolated static let point = "com.apple.Settings.extension.ui"

  @concurrent
  package nonisolated static func panes(in folder: URL, languages: [String]) async -> [Entry] {
    let bundles =
      (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
      ?? []
    return bundles.compactMap { url in
      guard let information = plist(url.appending(path: "Contents/Info.plist")),
        let attributes = information["EXAppExtensionAttributes"] as? [String: Any],
        attributes["EXExtensionPointIdentifier"] as? String == point,
        let settings = attributes["SettingsExtensionAttributes"] as? [String: Any],
        settings["allowsXAppleSystemPreferencesURLScheme"] as? Bool == true,
        let identifier = information["CFBundleIdentifier"] as? String, !left.contains(identifier),
        let address = URL(string: "x-apple.systempreferences:\(identifier)")
      else { return nil }
      let table = plist(url.appending(path: "Contents/Resources/InfoPlist.loctable")) ?? [:]
      let spoken = Bundle.preferredLocalizations(from: Array(table.keys), forPreferences: languages)
      func name(_ language: String) -> String? {
        (table[language] as? [String: Any])?["CFBundleDisplayName"] as? String
      }
      let english =
        name("en") ?? names[identifier] ?? information["CFBundleDisplayName"] as? String
      guard let title = spoken.lazy.compactMap(name).first ?? english else { return nil }
      let icons = information["CFBundleIcons"] as? [String: Any]
      let graphic = icons?["ISGraphicIconConfiguration"] as? [String: Any]
      let symbol = (graphic?["ISTypeIdentifier"] as? String).flatMap { URL(string: "type:\($0)") }
      return Entry(
        id: "setting:\(identifier)", kind: .setting, title: Shown.line(title),
        detail: "System Settings", url: address, symbol: symbol ?? url,
        otherNames: [english, settings["alt_name"] as? String].compactMap(\.self))
    }
  }

  @concurrent
  private nonisolated static func files(at paths: [String]) async -> [Entry] {
    paths.compactMap { path in
      let url = URL(filePath: path)
      return (try? url.checkResourceIsReachable()) == true ? file(at: url) : nil
    }
  }

  package nonisolated static func file(at url: URL) -> Entry? {
    let title = Shown.line(url.lastPathComponent)
    guard !title.isEmpty else { return nil }
    let folder = url.deletingLastPathComponent().path
    let home = URL.homeDirectory.path
    let place =
      folder == home
      ? "Home" : folder.hasPrefix(home + "/") ? String(folder.dropFirst(home.count + 1)) : folder
    return Entry(
      id: "file:\(url.path)", kind: .file, title: title, detail: Shown.line(place), url: url)
  }
}
