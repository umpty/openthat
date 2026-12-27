import Observation
package import OpenthatCore
package import SwiftUI

@Observable
package final class LoginModel {
  @ObservationIgnored private let item: any LoginItem
  package private(set) var state: LoginState
  package private(set) var hasFailed = false

  package init(item: any LoginItem) {
    self.item = item
    state = item.state
  }

  package func refresh() { state = item.state }

  package func set(_ isOn: Bool) {
    hasFailed = false
    do { try item.setEnabled(isOn) } catch { hasFailed = true }
    refresh()
    // The answer counts, not the absence of an error.
    if isOn, state == .off { hasFailed = true }
    if isOn, state == .refused { hasFailed = false }
  }

  package func openSettings() { item.openSettings() }
}

/// What the settings show and change.
@Observable
package final class SettingsModel {
  package private(set) var preferences: Preferences
  package private(set) var hasChoices = false
  package private(set) var couldNotForget = false
  @ObservationIgnored private let store: PreferencesStore
  @ObservationIgnored private let line: LineModel

  package init(store: PreferencesStore, line: LineModel) {
    self.store = store
    self.line = line
    preferences = store.current
    refresh()
  }

  package func refresh() {
    preferences = store.current
    hasChoices = line.hasChoices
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
}

package struct GeneralView: View {
  private let settings: SettingsModel
  private let login: LoginModel
  private let shortcut: ShortcutModel
  private let money: Money

  package init(settings: SettingsModel, login: LoginModel, shortcut: ShortcutModel, money: Money) {
    self.settings = settings
    self.login = login
    self.shortcut = shortcut
    self.money = money
  }

  package var body: some View {
    Form {
      Section {
        LabeledContent("Shortcut") {
          ShortcutField(model: shortcut).frame(width: Theme.Size.shortcut)
        }
        if let problem = shortcut.problem { failure(problem) }
        Toggle(
          "Open at login", isOn: Binding(get: { login.state == .on }, set: { login.set($0) }))
        if login.state == .refused {
          LabeledContent("Off in System Settings") {
            Button("Open System Settings", action: login.openSettings)
          }
        } else if login.hasFailed {
          failure("Not allowed by macOS")
        }
        Toggle("Show in menu bar", isOn: binding(\.isInMenuBar))
      }
      Section("Search") {
        Toggle("Files", isOn: binding(\.findsFiles))
        Toggle("System Settings", isOn: binding(\.findsSettings))
        LabeledContent("Exchange rates") {
          if let day { Text(day).foregroundStyle(.secondary) }
          if money.rates != nil { Button("Remove", action: money.remove) }
          Button(money.rates == nil ? "Get from \(Rates.source)" : "Update") {
            Task { await money.fetch() }
          }
          .disabled(money.isFetching)
        }
        if money.hasFailed { failure("No exchange rates from \(Rates.source)") }
        LabeledContent("Learned choices") {
          Button("Forget", action: settings.forget).disabled(!settings.hasChoices)
        }
        if settings.couldNotForget { failure("Could not be removed") }
      }
    }
    .formStyle(.grouped)
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: Theme.Size.settings)
    .onAppear {
      login.refresh()
      settings.refresh()
    }
  }

  private var day: String? {
    let calendar = Calendar(identifier: .gregorian)
    return money.rates.flatMap { calendar.date(from: $0.day) }?.formatted(
      Date.FormatStyle(calendar: calendar).day().month().year())
  }

  private func failure(_ text: String) -> some View {
    Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
  }

  private func binding<Value>(_ path: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
    Binding {
      settings.preferences[keyPath: path]
    } set: { value in
      settings.update { $0[keyPath: path] = value }
    }
  }
}
