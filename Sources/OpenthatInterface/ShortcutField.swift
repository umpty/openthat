package import AppKit
package import OpenthatCore
import SwiftUI

/// Shows a combination and records a new one after a click.
package final class ShortcutRecorder: NSButton {
  package var shortcut: Shortcut? { didSet { refresh() } }
  package var character: (UInt16) -> String? = { _ in nil }
  package var recorded: (Shortcut?) -> Void = { _ in }
  package var recording: (Bool) -> Void = { _ in }
  /// Hears the combinations that would go to another program.
  package var listen:
    (Shortcut.Modifiers, @escaping @MainActor (UInt16, ShortcutProblem?) -> Void) ->
      HotKeyRegistration? = { _, _ in nil }
  package var refused: (Shortcut, ShortcutProblem) -> Void = { _, _ in }
  private var listening: HotKeyRegistration?
  private var isRecording = false
  private var clicks: Any?

  package init() {
    super.init(frame: .zero)
    bezelStyle = .rounded
    font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    target = self
    action = #selector(begin)
    setAccessibilityLabel("Shortcut")
    refresh()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  package override var acceptsFirstResponder: Bool { true }
  package override var intrinsicContentSize: NSSize {
    NSSize(width: Theme.Size.shortcut, height: super.intrinsicContentSize.height)
  }

  private func refresh() {
    title = isRecording ? "Type shortcut" : shortcut?.label ?? "None"
    setAccessibilityValue(title)
  }

  @objc package func begin() {
    guard !isRecording, host?.makeFirstResponder(self) != false else { return }
    isRecording = true
    recording(true)
    refresh()
    // A click on anything that takes no keys would leave this field waiting.
    clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] event in
      MainActor.assumeIsolated { self?.endForClick(event) }
      return event
    }
    watchWindow()
  }

  private func end() {
    guard isRecording else { return }
    isRecording = false
    listening?.release()
    listening = nil
    clicks.map(NSEvent.removeMonitor)
    clicks = nil
    NotificationCenter.default.removeObserver(self)
    recording(false)
    refresh()
  }

  package func endForClick(_ event: NSEvent) {
    let isInside =
      event.windowNumber == host?.windowNumber
      && bounds.contains(convert(event.locationInWindow, from: nil))
    if !isInside { end() }
  }

  /// Without the keyboard this field must not hold the keys of all programs.
  private func watchWindow() {
    guard let host else { return }
    for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(windowLeft), name: name, object: host)
    }
  }

  @objc private func windowLeft() { end() }

  package override func viewWillMove(toWindow newWindow: NSWindow?) {
    super.viewWillMove(toWindow: newWindow)
    if newWindow == nil { end() }
  }

  package override func resignFirstResponder() -> Bool {
    end()
    return super.resignFirstResponder()
  }

  package override func keyDown(with event: NSEvent) {
    if !take(event) { super.keyDown(with: event) }
  }

  package override func performKeyEquivalent(with event: NSEvent) -> Bool {
    take(event) || super.performKeyEquivalent(with: event)
  }

  package override func flagsChanged(with event: NSEvent) {
    super.flagsChanged(with: event)
    guard isRecording else { return }
    listening?.release()
    listening = nil
    let modifiers = Shortcut.Modifiers(event.modifierFlags)
    guard !modifiers.isDisjoint(with: [.command, .control, .option]) else { return }
    listening = listen(modifiers) { [weak self] keyCode, problem in
      guard let self, isRecording else { return }
      let shortcut = Shortcut(keyCode: keyCode, character: character(keyCode), modifiers: modifiers)
      end()
      if let problem { refused(shortcut, problem) } else { recorded(shortcut) }
    }
  }

  private func take(_ event: NSEvent) -> Bool {
    guard isRecording, event.type == .keyDown else { return false }
    let modifiers = Shortcut.Modifiers(event.modifierFlags)
    if modifiers.isEmpty, event.keyCode == 53 {
      end()
    } else if modifiers.isEmpty, event.keyCode == 51 || event.keyCode == 117 {
      end()
      recorded(nil)
    } else {
      let shortcut = Shortcut(
        keyCode: event.keyCode, character: character(event.keyCode), modifiers: modifiers)
      guard shortcut.isUsable else { return true }
      end()
      recorded(shortcut)
    }
    return true
  }
}

extension Shortcut.Modifiers {
  package init(_ flags: NSEvent.ModifierFlags) {
    self = []
    if flags.contains(.control) { insert(.control) }
    if flags.contains(.option) { insert(.option) }
    if flags.contains(.shift) { insert(.shift) }
    if flags.contains(.command) { insert(.command) }
  }

  package var flags: NSEvent.ModifierFlags {
    var flags: NSEvent.ModifierFlags = []
    if contains(.control) { flags.insert(.control) }
    if contains(.option) { flags.insert(.option) }
    if contains(.shift) { flags.insert(.shift) }
    if contains(.command) { flags.insert(.command) }
    return flags
  }
}

struct ShortcutField: NSViewRepresentable {
  let model: ShortcutModel

  func makeNSView(context: Context) -> ShortcutRecorder {
    let recorder = ShortcutRecorder()
    recorder.character = model.character
    recorder.recording = { $0 ? model.keys.pause() : model.keys.resume() }
    recorder.listen = { model.keys.listen(with: $0, heard: $1) }
    recorder.refused = { model.refuse($0, because: $1) }
    recorder.recorded = { model.set($0) }
    return recorder
  }

  func updateNSView(_ recorder: ShortcutRecorder, context: Context) {
    recorder.shortcut = model.shortcut
  }
}
