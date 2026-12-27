import AppKit
package import OpenthatCore

/// Connects the parts.
package final class Application {
  package let store: PreferencesStore
  package let model: LineModel
  package let panel: LinePanel
  package private(set) lazy var settings = SettingsWindow(
    content: { [unowned self] in settingsView() },
    presenceChanged: { [weak self] in self?.presenceChanged($0) },
    askForFront: { [weak self] in self?.askForFront() })
  /// Whether there is a window, which gives the application a place in the Dock and the menus above.
  package var presenceChanged: (Bool) -> Void = { _ in }
  package var askForFront: () -> Void = {}
  /// Whether the mark belongs in the menu bar.
  package var markChanged: (Bool) -> Void = { _ in }
  package var quit: () -> Void = { NSApp.terminate(nil) }
  private let money: Money
  private let login: LoginModel
  private let key: GlobalKey
  private let shortcut: ShortcutModel

  package init(storage: any PreferencesStorage, around: Surroundings) {
    store = PreferencesStore(storage: storage)
    money = Money(around: around)
    model = LineModel(around: around, store: store, money: money)
    panel = LinePanel(model: model, line: LineView(model: model, around: around))
    login = LoginModel(item: around.login)
    key = GlobalKey(hotKeys: around.hotKeys, store: store)
    shortcut = ShortcutModel(key: key, store: store, character: around.character)
    key.pressed = { [weak self] in self?.panel.toggle() }
    model.finished = { [weak self] in self?.panel.dismiss() }
    model.commanded = { [weak self] in self?.obey($0) }
    store.changed = { [weak self] in self?.showMark() }
  }

  package func settingsView() -> GeneralView {
    GeneralView(
      settings: SettingsModel(store: store, line: model), login: login, shortcut: shortcut,
      money: money)
  }

  private func obey(_ command: Command) {
    switch command {
    case .settings: showSettings()
    case .quit: quit()
    }
  }

  private func showMark() { markChanged(store.current.isInMenuBar) }

  /// The first time nobody knows the shortcut yet, so it starts with the settings.
  package func start() {
    key.register()
    showMark()
    model.refreshCatalog()
    if store.isNew || key.problem != nil { showSettings() }
    store.start()
  }

  package func showSettings() {
    panel.dismiss()
    settings.show()
  }
}
