package import AppKit
package import OpenthatCore

/// The applications and settings of this Mac.
package protocol Catalog: AnyObject {
  /// Everything there is now, with the files at `paths` that still exist.
  func entries(remembered paths: [String]) async -> [Entry]
}

package protocol FileFinder: AnyObject {
  /// Files with names like the text. Nothing when the search was given up for a newer one.
  func files(named text: String) async -> [Entry]?
}

package protocol Opener: AnyObject {
  /// Whether it opened.
  func open(_ url: URL) async -> Bool
  func reveal(_ url: URL)
}

package protocol SymbolSource: AnyObject {
  /// A picture of `size` points, for a display with `scale` pixels in a point.
  func symbol(of entry: Entry, size: CGFloat, scale: CGFloat) async -> CGImage?
}

package protocol RatesSource: AnyObject {
  func fetch() async throws -> Rates
}

package protocol Clipboard: AnyObject {
  /// Whether the text is there now.
  func write(_ text: String) -> Bool
}

package enum LoginState: Sendable {
  case off
  case on
  /// The user switched it off in System Settings, and only that turns it on again.
  case refused
}

package protocol LoginItem: AnyObject {
  var state: LoginState { get }
  func setEnabled(_ isEnabled: Bool) throws
  func openSettings()
}

package protocol HotKeys: AnyObject {
  /// Called when a combination may have become free, or a key has moved to another place on the keyboard.
  var changed: () -> Void { get set }
  /// Calls `action` when the keys are pressed in any program, until the registration is released.
  /// Fails when the system or another program does not let go of the keys.
  func register(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void)
    -> Result<HotKeyRegistration, ShortcutProblem>
  /// Calls `heard` for the next key that is pressed with `modifiers`, also when another program or the system would get
  /// it. Says why when the combination cannot be had.
  func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  )
    -> HotKeyRegistration
}

/// A hot key that works until it is released.
package final class HotKeyRegistration {
  private var free: (@MainActor () -> Void)?

  package init(release: @escaping @MainActor () -> Void) {
    free = release
  }

  package func release() {
    free?()
    free = nil
  }
}

/// What the interface needs from the Mac.
package struct Surroundings {
  package var now: () -> Date
  package var locale: () -> Locale
  package var zone: () -> TimeZone
  /// Where the application keeps what it learned.
  package let folder: URL
  package let catalog: any Catalog
  package let files: any FileFinder
  package let opener: any Opener
  package let symbols: any SymbolSource
  package let rates: any RatesSource
  package let clipboard: any Clipboard
  package let watch: any ClipboardWatch
  package let paster: any Paster
  package let keyboard: any Keyboard
  package let windows: any Windows
  package let login: any LoginItem
  package let hotKeys: any HotKeys
  /// What a key types on the keyboard in use.
  package let character: (UInt16) -> String?
  /// What a program with this identifier is called.
  package let programName: (String) -> String?
  /// The identifier of the program at this place.
  package let programIdentifier: (URL) -> String?

  package init(
    now: @escaping () -> Date, locale: @escaping () -> Locale, zone: @escaping () -> TimeZone,
    folder: URL,
    catalog: any Catalog, files: any FileFinder, opener: any Opener, symbols: any SymbolSource,
    rates: any RatesSource, clipboard: any Clipboard, watch: any ClipboardWatch, paster: any Paster,
    keyboard: any Keyboard, windows: any Windows, login: any LoginItem, hotKeys: any HotKeys,
    character: @escaping (UInt16) -> String?,
    programName: @escaping (String) -> String?,
    programIdentifier: @escaping (URL) -> String?
  ) {
    self.now = now
    self.locale = locale
    self.zone = zone
    self.folder = folder
    self.catalog = catalog
    self.files = files
    self.opener = opener
    self.symbols = symbols
    self.rates = rates
    self.clipboard = clipboard
    self.watch = watch
    self.paster = paster
    self.keyboard = keyboard
    self.windows = windows
    self.login = login
    self.hotKeys = hotKeys
    self.character = character
    self.programName = programName
    self.programIdentifier = programIdentifier
  }
}
