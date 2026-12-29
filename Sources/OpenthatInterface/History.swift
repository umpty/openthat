import Foundation
package import Observation
package import OpenthatCore

/// Whether macOS lets this program read what others copied.
package enum ClipboardAccess: Sendable {
  case allowed
  /// macOS asks at every copy, or never lets it through. System Settings has the choice.
  case refused
}

package protocol ClipboardWatch: AnyObject {
  var access: ClipboardAccess { get }
  /// Calls `copied` for everything that may be kept, until it is stopped, and `withdrawn` for a copy that got a mark
  /// for a secret after it was handed over.
  func start(
    leavingOut: @escaping () -> Set<String>, copied: @escaping (Copied) -> Void,
    withdrawn: @escaping (Copied) -> Void)
  func stop()
  /// Reads once, so that macOS asks for its permission.
  func ask()
  func openSettings()
}

package protocol Paster: AnyObject {
  /// Whether macOS lets this program press keys in others.
  var isAllowed: Bool { get }
  func ask()
  /// Puts it on the clipboard.
  func copy(_ copied: Copied) -> Bool
  /// Presses the keys for pasting in the program in front.
  func paste()
}

/// Keeps what is copied, when the user wants that.
@Observable
package final class History {
  private static let day: TimeInterval = 24 * 3600
  private static let tidying = Duration.seconds(3600)

  package private(set) var clips: [Clip] = []
  package private(set) var access = ClipboardAccess.allowed
  /// Something could not be written or deleted.
  package private(set) var hasFailed = false
  @ObservationIgnored package var changed: () -> Void = {}
  @ObservationIgnored private let store: ClipStore
  @ObservationIgnored private let preferences: PreferencesStore
  @ObservationIgnored private let around: Surroundings
  @ObservationIgnored private var isWatching = false
  @ObservationIgnored private var tidy: Task<Void, Never>?
  @ObservationIgnored private var work: Task<Void, Never>?

  package init(around: Surroundings, preferences: PreferencesStore) {
    self.around = around
    self.preferences = preferences
    store = ClipStore(folder: around.folder.appending(path: "clipboard"))
  }

  /// One change after another, in the order in which they came.
  private func change(_ body: @escaping @Sendable (ClipStore) async throws -> Void) {
    let before = work
    work = Task {
      await before?.value
      do {
        try await body(store)
        hasFailed = false
      } catch {
        hasFailed = true
      }
      clips = await store.clips
      changed()
    }
  }

  package func isDone() async { await work?.value }

  /// Follows the preferences.
  package func update() {
    let isWanted = preferences.current.keepsClipboard
    refreshAccess()
    if isWanted, !isWatching {
      around.watch.start(
        leavingOut: { [preferences] in preferences.current.leftOut },
        copied: { [weak self] copied in
          guard let self else { return }
          let date = around.now()
          change { try await $0.add(copied, at: date) }
        },
        withdrawn: { [weak self] copied in self?.change { try await $0.remove(copy: copied) } })
    } else if !isWanted, isWatching {
      around.watch.stop()
    }
    isWatching = isWanted
    tidyUp()
    tidy?.cancel()
    tidy = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: Self.tidying)
        guard !Task.isCancelled, let self, !clips.isEmpty else { return }
        tidyUp()
      }
    }
  }

  package func refreshAccess() {
    let now = preferences.current.keepsClipboard ? around.watch.access : .allowed
    if now != access { access = now }
  }

  private func tidyUp() {
    let oldest = around.now() - Double(preferences.current.clipboardDays) * Self.day
    change { try await $0.tidy(olderThan: oldest) }
  }

  package func contents(of clip: Clip) async -> Copied? { await store.contents(of: clip.id) }

  package func use(_ clip: Clip) {
    let date = around.now()
    change { try await $0.use(clip.id, at: date) }
  }

  package func remove(_ clip: Clip) { change { try await $0.remove(clip.id) } }

  package func removeAll() { change { try await $0.removeAll() } }
}
