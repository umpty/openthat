package import Observation
package import OpenthatCore

/// The shortcuts that work in every program, and why one does not when it does not.
@Observable
package final class GlobalKeys {
  package private(set) var problems: [Action: ShortcutProblem] = [:]
  @ObservationIgnored package var pressed: (Action) -> Void = { _ in }
  @ObservationIgnored private var registrations: [Action: HotKeyRegistration] = [:]
  @ObservationIgnored private var isPaused = false
  @ObservationIgnored private let hotKeys: any HotKeys
  @ObservationIgnored private let store: PreferencesStore

  package init(hotKeys: any HotKeys, store: PreferencesStore) {
    self.hotKeys = hotKeys
    self.store = store
    hotKeys.changed = { [weak self] in self?.register() }
  }

  /// Gives the keys back to the system while the user types a new combination.
  package func pause() {
    isPaused = true
    release()
  }

  package func resume() {
    isPaused = false
    register()
  }

  /// Hears the next key that is pressed with `modifiers`, whoever would get it.
  package func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  ) -> HotKeyRegistration { hotKeys.listen(with: modifiers, heard: heard) }

  /// Uses `shortcut` from now on, or leaves everything as it was and says why.
  package func set(_ shortcut: Shortcut?, for action: Action) -> ShortcutProblem? {
    let current = store.current.shortcuts
    if let shortcut, shortcut != current[action] {
      if current.contains(where: { $0.key != action && $0.value == shortcut }) { return .usedHere }
      release()
      defer { register() }
      switch hotKeys.register(shortcut, action: {}) {
      case .success(let trial): trial.release()
      case .failure(let problem): return problem
      }
    }
    store.update { $0.shortcuts[action] = shortcut }
    register()
    return nil
  }

  package func register() {
    release()
    guard !isPaused else { return }
    var problems: [Action: ShortcutProblem] = [:]
    for action in Action.allCases {
      guard let shortcut = store.current.shortcuts[action] else { continue }
      switch hotKeys.register(shortcut, action: { [weak self] in self?.pressed(action) }) {
      case .success(let registration): registrations[action] = registration
      case .failure(let reason): problems[action] = reason
      }
    }
    if problems != self.problems { self.problems = problems }
  }

  private func release() {
    for registration in registrations.values { registration.release() }
    registrations = [:]
  }
}

extension ShortcutProblem {
  package var label: String {
    switch self {
    case .usedByApplication: "Used by another application"
    case .usedBySystem: "Used by macOS"
    case .usedHere: "Used by openthat"
    case .refused: "Not possible"
    }
  }
}

/// What the settings show of one shortcut.
@Observable
package final class ShortcutModel {
  package let action: Action
  package private(set) var shortcut: Shortcut?
  private var refusal: String?
  @ObservationIgnored let keys: GlobalKeys
  @ObservationIgnored let character: (UInt16) -> String?
  @ObservationIgnored private let store: PreferencesStore

  package init(
    _ action: Action, keys: GlobalKeys, store: PreferencesStore,
    character: @escaping (UInt16) -> String?
  ) {
    self.action = action
    self.keys = keys
    self.store = store
    self.character = character
    shortcut = store.current.shortcuts[action]
  }

  package func set(_ shortcut: Shortcut?) {
    refusal = nil
    if let problem = keys.set(shortcut, for: action), let shortcut {
      refuse(shortcut, because: problem)
    }
    self.shortcut = store.current.shortcuts[action]
  }

  package func refuse(_ shortcut: Shortcut, because problem: ShortcutProblem) {
    refusal =
      "\(shortcut.label) \(problem.label.prefix(1).lowercased() + problem.label.dropFirst())"
  }

  /// Why the shortcut does not work, or why the one just typed was not taken.
  package var problem: String? { refusal ?? keys.problems[action]?.label }
}
