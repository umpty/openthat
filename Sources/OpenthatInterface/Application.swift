import AppKit
package import OpenthatCore
package import SwiftUI

/// Connects the parts.
package final class Application {
  package let store: PreferencesStore
  package let model: LineModel
  package let clips: ClipModel
  package let history: History
  package let snippets: Snippets
  package let arrangement: Arrangement
  package let panel: LinePanel
  package let clipPanel: LinePanel
  package private(set) lazy var settings = SettingsWindow(
    content: { [unowned self] in settingsView($0) },
    presenceChanged: { [weak self] in self?.presenceChanged($0) },
    askForFront: { [weak self] in self?.askForFront() })
  /// Whether there is a window, which gives the application a place in the Dock and the menus above.
  package var presenceChanged: (Bool) -> Void = { _ in }
  package var askForFront: () -> Void = {}
  /// Whether the mark belongs in the menu bar.
  package var markChanged: (Bool) -> Void = { _ in }
  package var quit: () -> Void = { NSApp.terminate(nil) }
  private let around: Surroundings
  private let money: Money
  private let login: LoginModel
  private let keys: GlobalKeys

  package init(storage: any PreferencesStorage, around: Surroundings) {
    self.around = around
    store = PreferencesStore(storage: storage)
    money = Money(around: around)
    model = LineModel(around: around, store: store, money: money)
    history = History(around: around, preferences: store)
    clips = ClipModel(around: around, history: history)
    snippets = Snippets(around: around, preferences: store)
    arrangement = Arrangement(windows: around.windows)
    model.extras = [snippets, arrangement]
    panel = LinePanel(LineView(model: model, around: around), title: "openthat")
    clipPanel = LinePanel(ClipView(model: clips), title: "openthat clipboard")
    login = LoginModel(item: around.login)
    keys = GlobalKeys(hotKeys: around.hotKeys, store: store)
    keys.pressed = { [weak self] in self?.act($0) }
    model.finished = { [weak self] in self?.panel.dismiss() }
    clips.finished = { [weak self] in self?.clipPanel.dismiss() }
    model.commanded = { [weak self] in self?.obey($0) }
    store.changed = { [weak self] in self?.follow() }
  }

  package func settingsView(_ page: SettingsPage) -> AnyView {
    let settings = SettingsModel(store: store, line: model, history: history, around: around)
    func shortcut(_ action: Action) -> ShortcutModel {
      ShortcutModel(action, keys: keys, store: store, character: around.character)
    }
    return switch page {
    case .general:
      AnyView(
        GeneralView(settings: settings, login: login, shortcut: shortcut(.line), money: money))
    case .clipboard:
      AnyView(ClipboardSettings(settings: settings, shortcut: shortcut(.clipboard)))
    case .snippets:
      AnyView(SnippetSettings(settings: settings, snippets: snippets))
    case .windows:
      AnyView(
        WindowSettings(
          windows: around.windows, shortcuts: WindowLayout.allCases.map { shortcut(.window($0)) }))
    case .results: AnyView(ResultSettings(settings: settings, all: model.installed))
    }
  }

  private func act(_ action: Action) {
    switch action {
    case .line: panel.toggle()
    case .clipboard: clipPanel.isVisible ? clipPanel.dismiss() : showClipboard()
    case .window(let layout): arrangement.arrange(layout)
    }
  }

  private func obey(_ command: Command) {
    switch command {
    case .clipboard: showClipboard()
    case .settings: showSettings()
    case .quit: quit()
    }
  }

  private func showClipboard() {
    guard store.current.keepsClipboard else { return showSettings(.clipboard) }
    clipPanel.present()
  }

  private func follow() {
    markChanged(store.current.isInMenuBar)
    history.update()
    snippets.update()
  }

  /// The first time nobody knows the shortcut yet, so it starts with the settings.
  package func start() {
    keys.register()
    follow()
    model.refreshCatalog()
    if store.isNew || !keys.problems.isEmpty {
      showSettings(page(of: keys.problems.keys))
    }
    store.start()
  }

  /// Where the first shortcut stands that does not work.
  private func page(of problems: Dictionary<Action, ShortcutProblem>.Keys) -> SettingsPage {
    if problems.isEmpty || problems.contains(.line) { return .general }
    return problems.contains(.clipboard) ? .clipboard : .windows
  }

  package func showSettings(_ page: SettingsPage? = nil) {
    panel.dismiss()
    clipPanel.dismiss()
    settings.show(page)
  }
}
