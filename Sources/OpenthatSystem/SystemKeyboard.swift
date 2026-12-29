package import AppKit
import Carbon.HIToolbox
import OpenthatCore
package import OpenthatInterface

/// Hears keys in other programs, and presses them. It only listens beside the others, so it can never hold a key up.
package final class SystemKeyboard: Keyboard {
  /// On every key that this program presses, so that it does not hear itself.
  static let mark: Int64 = 0x6F70_656E
  private static let mostTyped = 200
  private static let mostInEvent = 16
  private static let beforeRestoring = Duration.milliseconds(400)

  private let pasteboard: NSPasteboard
  private var monitors: [Any] = []
  private var observer: (any NSObjectProtocol)?

  package init(pasteboard: NSPasteboard) { self.pasteboard = pasteboard }

  package var isAllowed: Bool { Trust.isGiven }

  private var canRead: Bool {
    guard #available(macOS 15.4, *) else { return true }
    return switch pasteboard.accessBehavior {
    case .ask, .alwaysDeny: false
    default: true
    }
  }

  package var clipboard: String? { canRead ? pasteboard.string(forType: .string) : nil }

  package func start(pressed: @escaping @MainActor (KeyPress) -> Void) {
    stop()
    let kinds: NSEvent.EventTypeMask = [
      .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown,
    ]
    let monitor = NSEvent.addGlobalMonitorForEvents(matching: kinds) { event in
      MainActor.assumeIsolated {
        if let press = Self.press(event) { pressed(press) }
      }
    }
    if let monitor { monitors.append(monitor) }
    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { _ in MainActor.assumeIsolated { pressed(.other) } }
  }

  package func stop() {
    for monitor in monitors { NSEvent.removeMonitor(monitor) }
    monitors = []
    observer.map(NSWorkspace.shared.notificationCenter.removeObserver)
    observer = nil
  }

  /// Where an accent that is typed with two keys has got to, which only this program can know: the system gives each
  /// of the two keys to the program in front as a key of its own.
  private static var accent: UInt32 = 0
  /// The layout that the keys are read with.
  static var layout: () -> KeyboardMap? = { KeyboardMap.current }

  /// What a key means for snippets. Nothing for our own.
  package static func press(_ event: NSEvent) -> KeyPress? {
    if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == mark { return nil }
    guard event.type == .keyDown, !IsSecureEventInputEnabled(),
      event.modifierFlags.isDisjoint(with: [.command, .control])
    else {
      accent = 0
      return .other
    }
    if event.keyCode == kVK_Delete {
      accent = 0
      return event.modifierFlags.contains(.option) ? .other : .erase
    }
    // Only an accent that waits, or the key that ends it, needs more than what the system says.
    if accent != 0 || event.characters?.isEmpty == true {
      switch layout()?.compose(event.keyCode, flags: event.modifierFlags, state: &accent) {
      case .waiting?: return nil
      case .text(let text)? where Self.isPrintable(text): return .text(text)
      default: break
      }
    }
    guard let text = event.characters, !text.isEmpty, isPrintable(text) else { return .other }
    return .text(text)
  }

  /// The arrows and the function keys have characters of their own, and return ends what was typed.
  private static func isPrintable(_ text: String) -> Bool {
    text.unicodeScalars.allSatisfy {
      $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value)
    }
  }

  /// Whether the field that has the keyboard is for a password. A test says it.
  package var isInPasswordField: () -> Bool = { SystemKeyboard.focusIsPassword }
  /// Presses a key. A test has no program in front to press it in.
  package var poster: (Int, CGEventFlags, String?) -> Void = {
    SystemKeyboard.post($0, $1, text: $2)
  }

  /// A field for a password says so, also when its program forgot to protect the keyboard.
  private static var focusIsPassword: Bool {
    if IsSecureEventInputEnabled() { return true }
    guard let program = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
      return false
    }
    let application = AXUIElementCreateApplication(program)
    AXUIElementSetMessagingTimeout(application, 0.2)
    var value: CFTypeRef?
    // SAFETY: the value is written by the call, and its type is looked at before it is used.
    guard
      unsafe AXUIElementCopyAttributeValue(
        application, kAXFocusedUIElementAttribute as CFString, &value) == .success,
      let value, CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return false }
    let element = unsafe unsafeDowncast(value, to: AXUIElement.self)
    var kind: CFTypeRef?
    guard
      unsafe AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &kind)
        == .success
    else { return false }
    return kind as? String == kAXSecureTextFieldSubrole
  }

  private static func post(_ code: Int, _ flags: CGEventFlags = [], text: String? = nil) {
    let source = CGEventSource(stateID: .privateState)
    source?.userData = Self.mark
    for isDown in [true, false] {
      let event = CGEvent(
        keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: isDown)
      event?.flags = flags
      if let text {
        let units = Array(text.utf16)
        // SAFETY: the pointer is only used during the call, with the real length.
        unsafe event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
      }
      event?.post(tap: .cghidEventTap)
    }
  }

  package func insert(_ insertion: Insertion) {
    guard !isInPasswordField() else { return }
    for _ in 0..<insertion.erasing { poster(kVK_Delete, [], nil) }
    if insertion.text.count <= Self.mostTyped, !insertion.text.contains(where: \.isNewline) {
      for part in Self.parts(insertion.text) { poster(0, [], part) }
    } else {
      paste(insertion.text)
    }
    for _ in 0..<insertion.back { poster(kVK_LeftArrow, [], nil) }
  }

  /// Pieces that fit into one key, without cutting a character.
  package static func parts(_ text: String) -> [String] {
    var parts: [String] = []
    for character in text {
      if let last = parts.last, last.utf16.count + String(character).utf16.count <= mostInEvent {
        parts[parts.count - 1].append(character)
      } else {
        parts.append(String(character))
      }
    }
    return parts
  }

  /// Return would send the text in many programs, so a longer text goes over the clipboard, which gets its own back.
  private func paste(_ text: String) {
    let before = canRead ? Self.copy(of: pasteboard) : nil
    pasteboard.clearContents()
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
    pasteboard.writeObjects([item])
    let count = pasteboard.changeCount
    poster(Int(KeyboardMap.current.keyCode(for: "v") ?? UInt16(kVK_ANSI_V)), .maskCommand, nil)
    guard let before else { return }
    Task {
      try? await Task.sleep(for: Self.beforeRestoring)
      guard pasteboard.changeCount == count else { return }
      // The mark keeps it out of the history, where it is or is not as the user left it.
      before.first?.setData(Data(), forType: .init(ClipRules.own))
      pasteboard.clearContents()
      pasteboard.writeObjects(before)
    }
  }

  package static func copy(of pasteboard: NSPasteboard) -> [NSPasteboardItem] {
    (pasteboard.pasteboardItems ?? []).map { item in
      let copy = NSPasteboardItem()
      for type in item.types {
        if let data = item.data(forType: type) { copy.setData(data, forType: type) }
      }
      return copy
    }
  }
}
