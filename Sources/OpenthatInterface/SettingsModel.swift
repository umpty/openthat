package import Foundation
package import Observation
package import OpenthatCore
package import SwiftUI

/// What the settings show and change.
@Observable
package final class SettingsModel {
  package private(set) var preferences: Preferences
  package private(set) var hasChoices = false
  package private(set) var couldNotForget = false
  @ObservationIgnored private let store: PreferencesStore
  @ObservationIgnored private let line: LineModel
  @ObservationIgnored package let history: History
  @ObservationIgnored let around: Surroundings
  /// Whether copies can be pasted into other programs.
  package private(set) var pastes = false

  package init(
    store: PreferencesStore, line: LineModel, history: History, around: Surroundings
  ) {
    self.store = store
    self.line = line
    self.history = history
    self.around = around
    preferences = store.current
    refresh()
  }

  package func refresh() {
    preferences = store.current
    hasChoices = line.hasChoices
    pastes = around.paster.isAllowed
    history.refreshAccess()
  }

  package func update(_ change: (inout Preferences) -> Void) {
    store.update(change)
    preferences = store.current
  }

  package func forget() {
    do {
      try line.forgetChoices()
      couldNotForget = false
    } catch {
      couldNotForget = true
    }
    refresh()
  }

  /// macOS asks for its permission at the first reading, and this is the moment for it.
  package func keepClipboard(_ isWanted: Bool) {
    if isWanted { around.watch.ask() }
    update { $0.keepsClipboard = isWanted }
  }

  /// The programs whose copies are not kept, by name.
  package var leftOut: [(id: String, name: String)] {
    preferences.leftOut.map { ($0, around.programName($0) ?? $0) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  package func leaveOut(_ programs: [URL]) {
    let found = programs.compactMap(around.programIdentifier)
    update { $0.leftOut.formUnion(found) }
  }

  package func isHidden(_ entry: Entry) -> Bool { preferences.hidden.contains(entry.id) }

  package func setHidden(_ isHidden: Bool, _ entry: Entry) {
    update {
      if isHidden { $0.hidden.insert(entry.id) } else { $0.hidden.remove(entry.id) }
    }
  }

  package func binding<Value>(_ path: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
    Binding {
      self.preferences[keyPath: path]
    } set: { value in
      self.update { $0[keyPath: path] = value }
    }
  }
}

/// Something that did not work, next to what it is about.
struct Failure: View {
  private let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
  }
}

struct ShortcutRow: View {
  private let name: String
  private let model: ShortcutModel

  init(_ name: String, _ model: ShortcutModel) {
    self.name = name
    self.model = model
  }

  var body: some View {
    LabeledContent(name) {
      ShortcutField(model: model).frame(width: Theme.Size.shortcut)
    }
    if let problem = model.problem { Failure(problem) }
  }
}
