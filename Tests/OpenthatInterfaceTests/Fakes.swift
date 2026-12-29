import AppKit
import Foundation
import OpenthatCore
import OpenthatInterface
import Testing

final class MemoryStorage: PreferencesStorage {
  private nonisolated(unsafe) var values: [String: Any] = [:]
  nonisolated func object(forKey key: String) -> Any? { unsafe values[key] }
  nonisolated func set(_ value: Any?, forKey key: String) { unsafe values[key] = value }
}

func made(_ title: String, _ kind: Kind = .application, _ detail: String = "Application") -> Entry {
  let path = kind == .file ? "/Users/sam/\(detail)/\(title)" : "/Applications/\(title).app"
  return Entry(
    id: kind == .file ? "file:\(path)" : "\(kind.rawValue):\(title)", kind: kind, title: title,
    detail: detail, url: URL(filePath: path))
}

let bankRates = Rates(
  day: DateComponents(year: 2026, month: 12, day: 24), perEuro: ["USD": 1.095, "GBP": 0.84])

/// A Mac that only does what a test says.
final class FakeMac: Catalog, FileFinder, Opener, SymbolSource, RatesSource, Clipboard, LoginItem,
  ClipboardWatch,
  Paster
{
  struct Refused: Error {}

  var now = Date(timeIntervalSince1970: 1_798_000_000)
  var locale = Locale(identifier: "en_US")
  var found: [Entry] = [
    made("Ledger"), made("Lectern"), made("Letterbox"),
    made("Language & Region", .setting, "System Settings"),
  ]
  var remembered: [String] = []
  var files: [Entry] = [
    made("lease-2027.pdf", .file, "Documents"), made("lecture notes.txt", .file, "Desktop"),
  ]
  var questions: [String] = []
  var opened: [URL] = []
  var revealed: [URL] = []
  var refusesToOpen = false
  var rates: Rates? = bankRates
  var fetches = 0
  var clipboard: String?
  var refusesClipboard = false
  var state = LoginState.off
  var refusal: LoginState?
  var hasOpenedSettings = false
  var access = ClipboardAccess.allowed
  var asks: [String] = []
  private(set) var copied: ((Copied) -> Void)?
  private(set) var leavingOut: (() -> Set<String>)?
  private(set) var withdrawn: ((Copied) -> Void)?
  var isAllowed = false
  var written: Copied?
  var pastes = 0
  let hotKeys = FakeHotKeys()
  let keyboard = FakeKeyboard()
  let windows = FakeWindows()
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "openthat-\(UUID().uuidString)")

  func entries(remembered paths: [String]) async -> [Entry] {
    remembered = paths
    return found + files.filter { paths.contains($0.url.path) }
  }
  func files(named text: String) async -> [Entry]? {
    questions.append(text)
    return files
  }
  func open(_ url: URL) async -> Bool {
    if !refusesToOpen { opened.append(url) }
    return !refusesToOpen
  }
  func reveal(_ url: URL) { revealed.append(url) }

  /// A square in a colour of its own for each entry.
  func symbol(of entry: Entry, size: CGFloat, scale: CGFloat) async -> CGImage? {
    let pixels = Int(size * scale)
    let hue = CGFloat(entry.title.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 100) / 100
    guard let picture = NSBitmapImageRep.empty(pixels),
      let context = NSGraphicsContext(bitmapImageRep: picture)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSColor(hue: hue, saturation: 0.6, brightness: 0.6, alpha: 1).setFill()
    let edge = CGFloat(pixels) / 12
    NSBezierPath(
      roundedRect: NSRect(x: 0, y: 0, width: pixels, height: pixels).insetBy(dx: edge, dy: edge),
      xRadius: edge * 2, yRadius: edge * 2
    ).fill()
    NSGraphicsContext.restoreGraphicsState()
    return picture.cgImage
  }

  func fetch() async throws -> Rates {
    fetches += 1
    guard let rates else { throw Refused() }
    return rates
  }
  func write(_ text: String) -> Bool {
    if !refusesClipboard { clipboard = text }
    return !refusesClipboard
  }
  func setEnabled(_ isEnabled: Bool) throws {
    if let refusal {
      state = refusal
      throw Refused()
    }
    state = isEnabled ? .on : .off
  }
  func openSettings() { hasOpenedSettings = true }

  func start(
    leavingOut: @escaping () -> Set<String>, copied: @escaping (Copied) -> Void,
    withdrawn: @escaping (Copied) -> Void
  ) {
    self.leavingOut = leavingOut
    self.copied = copied
    self.withdrawn = withdrawn
  }
  func stop() { copied = nil }
  func ask() { asks.append("asked") }
  func copy(_ copied: Copied) -> Bool {
    if !refusesClipboard { written = copied }
    return !refusesClipboard
  }
  func paste() { pastes += 1 }

  var surroundings: Surroundings {
    Surroundings(
      now: { self.now }, locale: { self.locale },
      zone: { TimeZone(identifier: "UTC") ?? .gmt }, folder: folder, catalog: self, files: self,
      opener: self, symbols: self, rates: self, clipboard: self, watch: self, paster: self,
      keyboard: keyboard, windows: windows,
      login: self, hotKeys: hotKeys, character: { _ in "t" },
      programName: { $0 == "com.example.letterbox" ? "Letterbox" : nil },
      programIdentifier: { "com.example.\($0.deletingPathExtension().lastPathComponent)" })
  }
}

extension NSBitmapImageRep {
  static func empty(_ pixels: Int) -> NSBitmapImageRep? {
    // SAFETY: without planes the picture makes and owns its memory.
    unsafe NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)
  }
}

final class FakeWindows: Windows {
  final class Window: WindowInFront {
    let key: AnyHashable
    var frame: CGRect
    /// The smallest size that it takes.
    var least = CGSize.zero
    init(_ key: String, _ frame: CGRect) {
      self.key = key
      self.frame = frame
    }
    func move(to frame: CGRect) {
      self.frame = CGRect(
        x: frame.minX, y: frame.minY, width: max(frame.width, least.width),
        height: max(frame.height, least.height))
    }
  }

  var isAllowed = true
  var asks = 0
  var screens = [CGRect(x: 0, y: 25, width: 1440, height: 875)]
  var front: (any WindowInFront)?
  func ask() { asks += 1 }
}

final class FakeKeyboard: Keyboard {
  var isAllowed = true
  var clipboard: String?
  private(set) var pressed: (@MainActor (KeyPress) -> Void)?
  private(set) var written: [Insertion] = []

  func start(pressed: @escaping @MainActor (KeyPress) -> Void) { self.pressed = pressed }
  func stop() { pressed = nil }
  func insert(_ insertion: Insertion) { written.append(insertion) }

  func type(_ text: String) { for character in text { pressed?(.text(String(character))) } }
}

final class FakeHotKeys: HotKeys {
  var changed: () -> Void = {}
  var problem: ShortcutProblem?
  private(set) var actions: [Shortcut: @MainActor () -> Void] = [:]
  private(set) var listening: Shortcut.Modifiers?
  private(set) var heard: (@MainActor (UInt16, ShortcutProblem?) -> Void)?

  func register(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void)
    -> Result<HotKeyRegistration, ShortcutProblem>
  {
    if let problem { return .failure(problem) }
    actions[shortcut] = action
    return .success(HotKeyRegistration { [weak self] in self?.actions[shortcut] = nil })
  }

  func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  ) -> HotKeyRegistration {
    listening = modifiers
    self.heard = heard
    return HotKeyRegistration { [weak self] in
      self?.listening = nil
      self?.heard = nil
    }
  }
}

func copy(_ text: String, _ source: String? = "com.example.letterbox") -> Copied {
  Copied(forms: [.text: Data(text.utf8)], source: source)
}

/// A line on a Mac of its own.
final class Desk {
  let mac = FakeMac()
  let storage = MemoryStorage()
  let store: PreferencesStore
  let money: Money
  let model: LineModel
  let view: LineView
  private(set) var finishes = 0
  private(set) var commands: [Command] = []

  init(_ change: (FakeMac) -> Void = { _ in }) async {
    change(mac)
    let around = mac.surroundings
    store = PreferencesStore(storage: storage)
    money = Money(around: around)
    model = LineModel(around: around, store: store, money: money)
    view = LineView(model: model, around: around)
    model.finished = { [weak self] in self?.finishes += 1 }
    model.commanded = { [weak self] in self?.commands.append($0) }
    view.resized = { [weak view] height in
      view?.setFrameSize(NSSize(width: 640, height: height))
    }
    model.refreshCatalog()
    await model.catalogIsRead()
  }

  isolated deinit { try? FileManager.default.removeItem(at: mac.folder) }

  func type(_ text: String) async {
    model.type(text)
    await model.filesAreFound()
  }

  var titles: [String] { model.rows.map(\.title) }
  var chosen: String? { model.selection.map { titles[$0] } }

  func press(_ selector: Selector) -> Bool {
    view.control(view.field, textView: NSTextView(), doCommandBy: selector)
  }
}
