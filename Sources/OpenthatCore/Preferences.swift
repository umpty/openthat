package import Foundation

package struct Preferences: Sendable, Equatable {
  /// Opens the line from every program. Option and space until another one is chosen.
  package var shortcut: Shortcut? = Shortcut(keyCode: 49, character: nil, modifiers: .option)
  package var isInMenuBar = true
  package var findsFiles = true
  package var findsSettings = true

  package init() {}
}

/// Where preferences are kept. For the application these are the defaults of the user.
package protocol PreferencesStorage: AnyObject {
  func object(forKey key: String) -> Any?
  func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: PreferencesStorage {}

/// Keeps each preference under its own key, so that one that cannot be read does not take the others with it.
@MainActor
package final class PreferencesStore {
  private enum Key {
    static let shortcut = "shortcut"
    static let isInMenuBar = "isInMenuBar"
    static let findsFiles = "findsFiles"
    static let findsSettings = "findsSettings"
    static let hasStarted = "hasStarted"
  }

  private let storage: any PreferencesStorage
  package var changed: () -> Void = {}
  package private(set) var current: Preferences

  /// Whether this is the first start.
  package let isNew: Bool

  package init(storage: any PreferencesStorage) {
    self.storage = storage
    isNew = storage.object(forKey: Key.hasStarted) == nil
    var result = Preferences()
    func flag(_ key: String, _ standard: Bool) -> Bool {
      storage.object(forKey: key) as? Bool ?? standard
    }
    result.isInMenuBar = flag(Key.isInMenuBar, result.isInMenuBar)
    result.findsFiles = flag(Key.findsFiles, result.findsFiles)
    result.findsSettings = flag(Key.findsSettings, result.findsSettings)
    // No data at all means none was wished, and data that cannot be read leaves the standard one.
    if let data = storage.object(forKey: Key.shortcut) as? Data {
      let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data)
      if data.isEmpty {
        result.shortcut = nil
      } else if let shortcut, shortcut.isUsable {
        result.shortcut = shortcut
      }
    }
    current = result
  }

  package func start() { storage.set(true, forKey: Key.hasStarted) }

  package func update(_ change: (inout Preferences) -> Void) {
    var next = current
    change(&next)
    guard next != current else { return }
    if next.shortcut != current.shortcut {
      let data = next.shortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data()
      storage.set(data, forKey: Key.shortcut)
    }
    storage.set(next.isInMenuBar, forKey: Key.isInMenuBar)
    storage.set(next.findsFiles, forKey: Key.findsFiles)
    storage.set(next.findsSettings, forKey: Key.findsSettings)
    current = next
    changed()
  }
}
