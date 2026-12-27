package import Observation
package import OpenthatCore

/// The one shortcut that works in every program, and why it does not when it does not.
@Observable
package final class GlobalKey {
  package private(set) var problem: ShortcutProblem?
  @ObservationIgnored package var pressed: () -> Void = {}
  @ObservationIgnored private var registration: HotKeyRegistration?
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
  package func set(_ shortcut: Shortcut?) -> ShortcutProblem? {
    if let shortcut, shortcut != store.current.shortcut {
      release()
      defer { register() }
      switch hotKeys.register(shortcut, action: {}) {
      case .success(let trial): trial.release()
      case .failure(let problem): return problem
      }
    }
    store.update { $0.shortcut = shortcut }
    register()
    return nil
  }

  package func register() {
    release()
    guard !isPaused else { return }
    var problem: ShortcutProblem?
    if let shortcut = store.current.shortcut {
      switch hotKeys.register(shortcut, action: { [weak self] in self?.pressed() }) {
      case .success(let registration): self.registration = registration
      case .failure(let reason): problem = reason
      }
    }
    if problem != self.problem { self.problem = problem }
  }

  private func release() {
    registration?.release()
    registration = nil
  }
}

extension ShortcutProblem {
  package var label: String {
    switch self {
    case .usedByApplication: "Used by another application"
    case .usedBySystem: "Used by macOS"
    case .refused: "Not possible"
    }
  }
}

/// What the settings show of the shortcut.
@Observable
package final class ShortcutModel {
  package private(set) var shortcut: Shortcut?
  private var refusal: String?
  @ObservationIgnored let key: GlobalKey
  @ObservationIgnored let character: (UInt16) -> String?
  @ObservationIgnored private let store: PreferencesStore

  package init(key: GlobalKey, store: PreferencesStore, character: @escaping (UInt16) -> String?) {
    self.key = key
    self.store = store
    self.character = character
    shortcut = store.current.shortcut
  }

  package func set(_ shortcut: Shortcut?) {
    refusal = nil
    if let problem = key.set(shortcut), let shortcut { refuse(shortcut, because: problem) }
    self.shortcut = store.current.shortcut
  }

  package func refuse(_ shortcut: Shortcut, because problem: ShortcutProblem) {
    refusal =
      "\(shortcut.label) \(problem.label.prefix(1).lowercased() + problem.label.dropFirst())"
  }

  /// Why the shortcut does not work, or why the one just typed was not taken.
  package var problem: String? { refusal ?? key.problem?.label }
}
