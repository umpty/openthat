import AppKit
import OpenthatCore
import OpenthatInterface
import Testing

struct SettingsTests {
  @Test func the_shortcut_says_why_it_does_not_work() {
    let mac = FakeMac()
    let store = PreferencesStore(storage: MemoryStorage())
    let key = GlobalKeys(hotKeys: mac.hotKeys, store: store)
    let model = ShortcutModel(.line, keys: key, store: store, character: { _ in "k" })
    key.register()
    #expect(mac.hotKeys.actions.count == 1 && model.problem == nil)
    let other = Shortcut(keyCode: 40, character: "k", modifiers: [.command, .shift])
    mac.hotKeys.problem = .usedBySystem
    model.set(other)
    #expect(model.problem == "⇧⌘K used by macOS" && model.shortcut?.label == "⌥Space")
    mac.hotKeys.problem = nil
    model.set(other)
    #expect(model.problem == nil && Array(mac.hotKeys.actions.keys) == [other])
    key.pause()
    #expect(mac.hotKeys.actions.isEmpty)
    key.resume()
    #expect(mac.hotKeys.actions.count == 1)
    model.set(nil)
    #expect(mac.hotKeys.actions.isEmpty && model.shortcut == nil)
  }

  @Test func opening_at_login_believes_what_macos_says() {
    let mac = FakeMac()
    let login = LoginModel(item: mac)
    login.set(true)
    #expect(login.state == .on && !login.hasFailed)
    login.set(false)
    mac.refusal = .off
    login.set(true)
    #expect(login.state == .off && login.hasFailed)
    mac.refusal = .refused
    login.set(true)
    #expect(login.state == .refused && !login.hasFailed)
    login.openSettings()
    #expect(mac.hasOpenedSettings)
  }

  @Test func settings_change_what_is_kept() async {
    let desk = await Desk()
    await desk.type("ledger")
    await desk.model.open()
    let settings = SettingsModel(
      store: desk.store, line: desk.model,
      history: History(around: desk.mac.surroundings, preferences: desk.store),
      around: desk.mac.surroundings)
    #expect(settings.hasChoices)
    settings.forget()
    #expect(!settings.hasChoices && !settings.couldNotForget)
    settings.update { $0.isInMenuBar = false }
    #expect(!desk.store.current.isInMenuBar && !settings.preferences.isInMenuBar)
    let ledger = made("Ledger")
    #expect(!settings.isHidden(ledger))
    settings.setHidden(true, ledger)
    #expect(settings.isHidden(ledger) && desk.store.current.hidden == [ledger.id])
    settings.setHidden(false, ledger)
    #expect(desk.store.current.hidden.isEmpty)
    settings.keepClipboard(true)
    #expect(desk.store.current.keepsClipboard && desk.mac.asks == ["asked"])
    settings.leaveOut([URL(filePath: "/Applications/letterbox.app"), URL(filePath: "/b.app")])
    #expect(settings.leftOut.map(\.name) == ["com.example.b", "Letterbox"])
  }

  @Test func the_menus_have_the_keys_of_the_mac() throws {
    let target = NSObject()
    let main = Menus.main(settings: target, #selector(NSObject.copy))
    let items = main.items.compactMap(\.submenu).flatMap(\.items)
    #expect(
      Set(items.map(\.keyEquivalent)).isSuperset(of: [",", "q", "x", "c", "v", "a", "z", "w"]))
    let mark = Menus.mark(
      target: target, open: #selector(NSObject.copy), settings: #selector(NSObject.copy))
    #expect(mark.items.map(\.title) == ["Open", "Settings…", "", "Quit openthat"])
    #expect(mark.items.prefix(2).allSatisfy { $0.target === target })
  }

  @Test func a_later_start_only_waits_for_its_shortcut() async {
    let mac = FakeMac()
    defer { try? FileManager.default.removeItem(at: mac.folder) }
    let storage = MemoryStorage()
    PreferencesStore(storage: storage).start()
    let application = Application(storage: storage, around: mac.surroundings)
    var marks: [Bool] = []
    var hasQuit = false
    application.markChanged = { marks.append($0) }
    application.quit = { hasQuit = true }
    application.start()
    #expect(application.settings.window == nil && mac.hotKeys.actions.count == 1)
    application.store.update { $0.isInMenuBar = false }
    #expect(marks == [true, false])
    await application.model.catalogIsRead()
    application.model.type("quit openthat")
    await application.model.open()
    #expect(hasQuit && !application.panel.isVisible)
    #expect(application.panel.canBecomeKey && !application.panel.canBecomeMain)
  }
}
