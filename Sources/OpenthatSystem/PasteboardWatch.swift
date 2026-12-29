package import AppKit
import Carbon.HIToolbox
package import OpenthatCore
package import OpenthatInterface

/// Looks whether something was copied. macOS has no message for that, only a number that goes up.
package final class PasteboardWatch: ClipboardWatch {
  private static let quick = Duration.milliseconds(400)
  /// While nobody touches the Mac nothing is copied by hand.
  private static let slow = Duration.seconds(1)
  private static let quiet: TimeInterval = 20
  private static let settling = Duration.milliseconds(120)
  private static let mostFiles = 1000

  private let pasteboard: NSPasteboard
  private let front: () -> String?
  private var watching: Task<Void, Never>?
  private var observer: (any NSObjectProtocol)?
  /// For a test, which cannot make a program that is slow.
  package var afterReading: () -> Void = {}
  /// The forms that were fetched, for a test of what is not.
  package private(set) var asked: [String] = []
  private var seen = 0
  /// The last copy that was handed over, until the next one.
  private var kept: (copy: Copied, count: Int)?
  /// Every program that was in front since the last look. The copy can be from any of them.
  private var sources: Set<String> = []

  package init(
    pasteboard: NSPasteboard,
    front: @escaping () -> String? = {
      NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
  ) {
    self.pasteboard = pasteboard
    self.front = front
  }

  package var access: ClipboardAccess {
    guard #available(macOS 15.4, *) else { return .allowed }
    return switch pasteboard.accessBehavior {
    case .ask, .alwaysDeny: .refused
    default: .allowed
    }
  }

  package func ask() { _ = pasteboard.string(forType: .string) }

  package func openSettings() {
    let address =
      "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Pasteboard"
    if let url = URL(string: address) { NSWorkspace.shared.open(url) }
  }

  package func start(
    leavingOut: @escaping () -> Set<String>, copied: @escaping (Copied) -> Void,
    withdrawn: @escaping (Copied) -> Void
  ) {
    stop()
    // What was there before was not copied for the history.
    seen = pasteboard.changeCount
    sources = Set([front()].compactMap(\.self))
    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.noteSource() }
    }
    watching = Task { [weak self] in
      while !Task.isCancelled {
        let idle = CGEventSource.secondsSinceLastEventType(
          .combinedSessionState, eventType: .keyDown)
        let click = CGEventSource.secondsSinceLastEventType(
          .combinedSessionState, eventType: .leftMouseDown)
        let pause = min(idle, click) > Self.quiet ? Self.slow : Self.quick
        try? await Task.sleep(for: pause, tolerance: pause / 4)
        guard !Task.isCancelled, let self else { return }
        // A program that marks a secret does that a moment after the text.
        if pasteboard.changeCount != seen { try? await Task.sleep(for: Self.settling) }
        if let found = look(leavingOut: leavingOut()) { copied(found) }
        if let late = late() { withdrawn(late) }
      }
    }
  }

  private func noteSource() { if let front = front() { sources.insert(front) } }

  package func stop() {
    watching?.cancel()
    watching = nil
    observer.map(NSWorkspace.shared.notificationCenter.removeObserver)
    observer = nil
  }

  private var kinds: [String] {
    items.flatMap(\.types).map(\.rawValue) + (pasteboard.types ?? []).map(\.rawValue)
  }

  /// What is new and may be kept.
  package func look(leavingOut leftOut: Set<String>) -> Copied? {
    let count = pasteboard.changeCount
    noteSource()
    defer { sources = Set([front()].compactMap(\.self)) }
    guard count != seen else { return nil }
    seen = count
    kept = nil
    guard access == .allowed else { return nil }
    // The marks are read before anything else.
    guard ClipRules.allows(types: kinds, sources: sources, leftOut: leftOut) else { return nil }
    let found = read()
    afterReading()
    // A program can mark a secret a moment after it wrote the text, so the marks are read once more.
    guard ClipRules.allows(types: kinds, sources: sources, leftOut: leftOut) else { return nil }
    // Another copy came in between, so the marks can be those of the other one. The next look has the new one.
    guard pasteboard.changeCount == count else { return nil }
    kept = found.map { ($0, count) }
    return found
  }

  /// The copy that was handed over, when the very same copy has got a mark for a secret since. Anything that was written
  /// on the clipboard after it, by anybody, is another copy and leaves it alone, and so is the mark of this program.
  package func late() -> Copied? {
    guard let (copy, count) = kept else { return nil }
    guard pasteboard.changeCount == count else {
      kept = nil
      return nil
    }
    guard !ClipRules.markers.isDisjoint(with: kinds) else { return nil }
    kept = nil
    return copy
  }

  private var items: [NSPasteboardItem] { pasteboard.pasteboardItems ?? [] }

  /// One form at a time, and each is let go of as soon as it is known to be too much.
  private func read() -> Copied? {
    let types = Set(kinds)
    asked = []
    var forms: [Copied.Form: Data] = [:]
    var size: (width: Int, height: Int)?
    var room = Copied.mostBytes
    func fetch(_ type: NSPasteboard.PasteboardType, as form: Copied.Form) -> Bool {
      asked.append(type.rawValue)
      let data: Data? = autoreleasepool {
        guard let data = pasteboard.data(forType: type) else { return nil }
        return data.count <= room ? data : Data()
      }
      guard let data else { return true }
      guard !data.isEmpty else { return false }
      room -= data.count
      forms[form] = data
      return true
    }
    let files =
      types.contains(NSPasteboard.PasteboardType.fileURL.rawValue)
      ? items.prefix(Self.mostFiles).compactMap {
        $0.string(forType: .fileURL).flatMap { NSURL(string: $0)?.filePathURL?.absoluteString }
      } : []
    if !files.isEmpty {
      forms[.files] = Data(files.joined(separator: "\n").utf8)
    } else {
      guard fetch(.string, as: .text), fetch(.rtf, as: .rich), fetch(.html, as: .page) else {
        return nil
      }
      if forms[.text] == nil, let picture = picture(types, room: room) {
        forms[.picture] = picture.data
        size = (picture.width, picture.height)
      }
    }
    let copied = Copied(
      forms: forms, size: size,
      source: sources.count == 1 ? sources.first : front())
    return copied.bytes > 0 && copied.bytes <= Copied.mostBytes ? copied : nil
  }

  private func picture(_ types: Set<String>, room: Int) -> (data: Data, width: Int, height: Int)? {
    asked.append("picture")
    return autoreleasepool {
      let png = pasteboard.data(forType: .png)
      if let png, png.count > room { return nil }
      guard let data = png ?? pasteboard.data(forType: .tiff), data.count <= 10 * room,
        let picture = NSBitmapImageRep(data: data),
        let kept = png ?? picture.representation(using: .png, properties: [:]),
        kept.count <= room
      else { return nil }
      return (kept, picture.pixelsWide, picture.pixelsHigh)
    }
  }
}

package final class SystemPaster: Paster {
  private static let pause = Duration.milliseconds(60)

  private let pasteboard: NSPasteboard

  package init(pasteboard: NSPasteboard) { self.pasteboard = pasteboard }

  package var isAllowed: Bool { CGPreflightPostEventAccess() }

  package func ask() { _ = CGRequestPostEventAccess() }

  package func copy(_ copied: Copied) -> Bool {
    var items: [NSPasteboardItem] = []
    if copied.files.isEmpty {
      let item = NSPasteboardItem()
      let types: [(Copied.Form, NSPasteboard.PasteboardType)] = [
        (.text, .string), (.rich, .rtf), (.page, .html), (.picture, .png),
      ]
      for (form, type) in types {
        if let data = copied.forms[form] { item.setData(data, forType: type) }
      }
      items = [item]
    } else {
      items = copied.files.map { file in
        let item = NSPasteboardItem()
        item.setString(file.absoluteString, forType: .fileURL)
        return item
      }
    }
    // The mark keeps it out of the history, where it is already: a copy that is deleted must not come back.
    items.first?.setData(Data(), forType: .init(ClipRules.own))
    pasteboard.clearContents()
    return pasteboard.writeObjects(items)
  }

  package func paste() {
    let key = KeyboardMap.current.keyCode(for: "v") ?? UInt16(kVK_ANSI_V)
    Task {
      // The program in front needs a moment to get the keyboard back.
      try? await Task.sleep(for: Self.pause)
      let source = CGEventSource(stateID: .privateState)
      for isDown in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
      }
    }
  }
}

package enum Programs {
  package static func name(_ identifier: String) -> String? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
      .flatMap { SystemCatalog.application(at: $0) }?.title
  }
}
