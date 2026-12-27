import AppKit
import OpenthatCore
import OpenthatInterface
import OpenthatSystem

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
  private let application = Application(
    storage: UserDefaults.standard,
    around: Surroundings(
      now: { Date() }, locale: { .autoupdatingCurrent },
      zone: { .autoupdatingCurrent },
      folder: URL.applicationSupportDirectory.appending(path: "openthat"),
      catalog: SystemCatalog(), files: SpotlightFinder(), opener: SystemOpener(),
      symbols: SystemSymbols(), rates: BankRates(),
      clipboard: SystemClipboard(pasteboard: .general),
      watch: PasteboardWatch(pasteboard: .general), paster: SystemPaster(pasteboard: .general),
      keyboard: SystemKeyboard(pasteboard: .general), windows: SystemWindows(),
      login: SystemLoginItem(),
      hotKeys: CarbonHotKeys(),
      character: { KeyboardMap.current.character(for: $0) }, programName: { Programs.name($0) },
      programIdentifier: { Bundle(url: $0)?.bundleIdentifier }))
  private var statusItem: NSStatusItem?

  func applicationDidFinishLaunching(_ notification: Notification) {
    endOtherCopies()
    NSApp.mainMenu = Menus.main(settings: self, #selector(showSettings))
    application.presenceChanged = { NSApp.setActivationPolicy($0 ? .regular : .accessory) }
    application.markChanged = { [weak self] in self?.showMark($0) }
    application.askForFront = Self.askForFront
    application.start()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    application.showSettings()
    return false
  }

  private func showMark(_ isShown: Bool) {
    guard isShown != (statusItem != nil) else { return }
    if let statusItem {
      NSStatusBar.system.removeStatusItem(statusItem)
      self.statusItem = nil
    } else {
      let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
      item.button?.image = Mark.image
      item.menu = Menus.mark(
        target: self, open: #selector(showLine), settings: #selector(showSettings))
      statusItem = item
    }
  }

  @objc private func showLine() { application.panel.present() }

  @objc private func showSettings() { application.showSettings() }

  private static func askForFront() {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
  }

  /// The copy that was opened last stays, so that a new version takes over from the old one.
  private func endOtherCopies() {
    let copies = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    for copy in copies where copy.processIdentifier != getpid() { copy.terminate() }
  }
}
