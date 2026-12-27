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
  private static let mostFiles = 1000

  private let pasteboard: NSPasteboard
  private let front: () -> String?
  private var watching: Task<Void, Never>?
  private var observer: (any NSObjectProtocol)?
  private var seen = 0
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
    leavingOut: @escaping () -> Set<String>, copied: @escaping (Copied) -> Void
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
        if let found = look(leavingOut: leavingOut()) { copied(found) }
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

  /// What is new and may be kept.
  package func look(leavingOut leftOut: Set<String>) -> Copied? {
    let count = pasteboard.changeCount
    noteSource()
    defer { sources = Set([front()].compactMap(\.self)) }
    guard count != seen else { return nil }
    seen = count
    guard access == .allowed else { return nil }
    let types =
      items.flatMap(\.types).map(\.rawValue)
      + (pasteboard.types ?? []).map(\.rawValue)
    // The marks are read before anything else.
    guard ClipRules.allows(types: types, sources: sources, leftOut: leftOut) else { return nil }
    let found = read(types: Set(types))
    // Another copy came in between, so the marks can be those of the other one. The next look has the new one.
    guard pasteboard.changeCount == count else {
      seen = count
      return nil
    }
    return found
  }

  private var items: [NSPasteboardItem] { pasteboard.pasteboardItems ?? [] }

  private func read(types: Set<String>) -> Copied? {
    var forms: [Copied.Form: Data] = [:]
    var size: (width: Int, height: Int)?
    let files =
      types.contains(NSPasteboard.PasteboardType.fileURL.rawValue)
      ? items.prefix(Self.mostFiles).compactMap {
        $0.string(forType: .fileURL).flatMap { NSURL(string: $0)?.filePathURL?.absoluteString }
      } : []
    if !files.isEmpty {
      forms[.files] = Data(files.joined(separator: "\n").utf8)
    } else {
      if let text = pasteboard.string(forType: .string) { forms[.text] = Data(text.utf8) }
      forms[.rich] = pasteboard.data(forType: .rtf)
      forms[.page] = pasteboard.data(forType: .html)
      if forms[.text] == nil, let picture = picture(types) {
        forms[.picture] = picture.data
        size = (picture.width, picture.height)
      }
    }
    let copied = Copied(
      forms: forms, size: size,
      source: sources.count == 1 ? sources.first : front())
    return copied.bytes > 0 && copied.bytes <= Copied.mostBytes ? copied : nil
  }

  private func picture(_ types: Set<String>) -> (data: Data, width: Int, height: Int)? {
    let png = pasteboard.data(forType: .png)
    guard let data = png ?? pasteboard.data(forType: .tiff), data.count <= 10 * Copied.mostBytes,
      let picture = NSBitmapImageRep(data: data),
      let kept = png ?? picture.representation(using: .png, properties: [:])
    else { return nil }
    return (kept, picture.pixelsWide, picture.pixelsHigh)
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
