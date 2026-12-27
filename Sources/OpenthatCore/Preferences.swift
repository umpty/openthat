package import Foundation

/// What a shortcut can do in every program.
package enum Action: Hashable, CaseIterable, Sendable {
  case line
  case clipboard
  case window(WindowLayout)

  package static let allCases = [.line, .clipboard] + WindowLayout.allCases.map(Action.window)

  private var name: String {
    switch self {
    case .line: "line"
    case .clipboard: "clipboard"
    case .window(let layout): "window.\(layout.rawValue)"
    }
  }

  /// Option and space opens the line until another one is chosen. The others have none.
  package var standard: Shortcut? {
    self == .line ? Shortcut(keyCode: 49, character: nil, modifiers: .option) : nil
  }

  fileprivate var key: String { "shortcut.\(name)" }
}

package struct Preferences: Sendable, Equatable {
  package var shortcuts: [Action: Shortcut] = Action.allCases.reduce(into: [:]) {
    $0[$1] = $1.standard
  }
  package var isInMenuBar = true
  package var findsFiles = true
  package var findsSettings = true
  package var keepsClipboard = false
  /// How long something that was copied stays.
  package var clipboardDays = 30
  /// The programs whose copies are not kept, by their identifiers.
  package var leftOut: Set<String> = []
  /// The applications and panes that are never found, by the identifiers of their entries.
  package var hidden: Set<String> = []
  /// Whether a keyword becomes its snippet in every program.
  package var expandsSnippets = false

  package static let daysToChoose = [1, 7, 30, 90, 365]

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
    static let isInMenuBar = "isInMenuBar"
    static let findsFiles = "findsFiles"
    static let findsSettings = "findsSettings"
    static let keepsClipboard = "keepsClipboard"
    static let clipboardDays = "clipboardDays"
    static let leftOut = "leftOut"
    static let expandsSnippets = "expandsSnippets"
    static let hidden = "hidden"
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
    result.keepsClipboard = flag(Key.keepsClipboard, result.keepsClipboard)
    if let days = storage.object(forKey: Key.clipboardDays) as? Int,
      Preferences.daysToChoose.contains(days)
    {
      result.clipboardDays = days
    }
    result.leftOut = Set(storage.object(forKey: Key.leftOut) as? [String] ?? [])
    result.hidden = Set(storage.object(forKey: Key.hidden) as? [String] ?? [])
    result.expandsSnippets = flag(Key.expandsSnippets, result.expandsSnippets)
    // Empty data means that none was wished, and data that cannot be read leaves the standard one.
    for action in Action.allCases {
      guard let data = storage.object(forKey: action.key) as? Data else { continue }
      let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data)
      if data.isEmpty {
        result.shortcuts[action] = nil
      } else if let shortcut, shortcut.isUsable {
        result.shortcuts[action] = shortcut
      }
    }
    current = result
  }

  package func start() { storage.set(true, forKey: Key.hasStarted) }

  package func update(_ change: (inout Preferences) -> Void) {
    var next = current
    change(&next)
    guard next != current else { return }
    for action in Action.allCases where next.shortcuts[action] != current.shortcuts[action] {
      let data = next.shortcuts[action].flatMap { try? JSONEncoder().encode($0) } ?? Data()
      storage.set(data, forKey: action.key)
    }
    storage.set(next.isInMenuBar, forKey: Key.isInMenuBar)
    storage.set(next.findsFiles, forKey: Key.findsFiles)
    storage.set(next.findsSettings, forKey: Key.findsSettings)
    storage.set(next.keepsClipboard, forKey: Key.keepsClipboard)
    storage.set(next.clipboardDays, forKey: Key.clipboardDays)
    storage.set(next.leftOut.sorted(), forKey: Key.leftOut)
    storage.set(next.hidden.sorted(), forKey: Key.hidden)
    storage.set(next.expandsSnippets, forKey: Key.expandsSnippets)
    current = next
    changed()
  }
}
