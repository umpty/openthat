import AppKit
import OpenthatCore
import OpenthatInterface
import Testing

struct ShortcutTests {
  private let commandE = Shortcut(keyCode: 14, character: "e", modifiers: .command)

  private func key(_ code: UInt16, _ letter: String = "", _ flags: NSEvent.ModifierFlags = [])
    throws -> NSEvent
  {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
        context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false,
        keyCode: code))
  }

  private func mouse(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1))
  }

  @Test func recorder_takes_the_next_combination() throws {
    let recorder = ShortcutRecorder()
    recorder.character = { $0 == 14 ? "e" : nil }
    var recorded: [Shortcut?] = []
    var recording: [Bool] = []
    recorder.recorded = { recorded.append($0) }
    recorder.recording = { recording.append($0) }
    #expect(!recorder.performKeyEquivalent(with: try key(14, "e", .command)))
    recorder.begin()
    #expect(recorder.title == "Type shortcut")
    recorder.keyDown(with: try key(14, "e", .shift))
    #expect(recorded.isEmpty)
    #expect(recorder.performKeyEquivalent(with: try key(14, "e", .command)))
    recorder.begin()
    recorder.keyDown(with: try key(53))
    recorder.begin()
    recorder.keyDown(with: try key(51))
    #expect(recorded == [commandE, nil])
    #expect(recording == [true, false, true, false, true, false])
    recorder.shortcut = commandE
    #expect(recorder.title == "⌘E")
  }

  private func flags(_ flags: NSEvent.ModifierFlags) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
        context: nil,
        characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 55))
  }

  @Test func recorder_hears_keys_that_another_program_would_get() throws {
    let hotKeys = FakeHotKeys()
    let recorder = ShortcutRecorder()
    recorder.character = { _ in "e" }
    recorder.listen = { hotKeys.listen(with: $0, heard: $1) }
    var recorded: [Shortcut?] = []
    var refused: [Shortcut] = []
    recorder.recorded = { recorded.append($0) }
    recorder.refused = { shortcut, _ in refused.append(shortcut) }
    recorder.flagsChanged(with: try flags(.command))
    #expect(hotKeys.listening == nil)
    recorder.begin()
    recorder.flagsChanged(with: try flags(.shift))
    #expect(hotKeys.listening == nil)
    recorder.flagsChanged(with: try flags(.command))
    #expect(hotKeys.listening == .command)
    hotKeys.heard?(14, nil)
    #expect(recorded == [commandE])
    #expect(hotKeys.listening == nil)
    recorder.begin()
    recorder.flagsChanged(with: try flags(.command))
    hotKeys.heard?(14, .usedByApplication)
    #expect(refused == [commandE] && recorded.count == 1)
    recorder.begin()
    recorder.flagsChanged(with: try flags(.command))
    recorder.flagsChanged(with: try flags([]))
    #expect(hotKeys.listening == nil)
  }

  /// Whoever leaves the field must not leave the keys of all programs with it.
  @Test func recorder_ends_when_its_window_loses_the_keyboard() throws {
    let hotKeys = FakeHotKeys()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: .titled,
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let recorder = ShortcutRecorder()
    recorder.frame = NSRect(x: 10, y: 10, width: 100, height: 24)
    recorder.listen = { hotKeys.listen(with: $0, heard: $1) }
    var recording: [Bool] = []
    recorder.recording = { recording.append($0) }
    window.contentView?.addSubview(recorder)
    func begin() throws {
      recorder.begin()
      recorder.flagsChanged(with: try flags(.command))
      #expect(hotKeys.listening == .command && recording.last == true)
    }
    let center = NotificationCenter.default
    let ends: [() throws -> Void] = [
      { center.post(name: NSWindow.didResignKeyNotification, object: window) },
      { center.post(name: NSWindow.willCloseNotification, object: window) },
      { recorder.endForClick(try mouse(.leftMouseDown, NSPoint(x: 200, y: 80))) },
      { recorder.removeFromSuperview() },
    ]
    for end in ends {
      try begin()
      try end()
      #expect(hotKeys.listening == nil && recording.last == false)
    }
  }

  @Test func modifiers_survive_both_ways() {
    let all: Shortcut.Modifiers = [.control, .option, .shift, .command]
    #expect(Shortcut.Modifiers(all.flags) == all)
    #expect(Shortcut.Modifiers(.capsLock).isEmpty)
  }

  @Test func names_keys_that_type_nothing() {
    #expect(Shortcut(keyCode: 122, character: nil, modifiers: []).label == "F1")
    #expect(Shortcut(keyCode: 122, character: nil, modifiers: []).isUsable)
    #expect(Shortcut(keyCode: 200, character: nil, modifiers: .shift).label == "⇧Key 200")
    #expect(!Shortcut(keyCode: 14, character: "e", modifiers: .shift).isUsable)
    #expect(ShortcutProblem.usedBySystem.label == "Used by macOS")
    #expect(ShortcutProblem.usedHere.label == "Used by openthat")
    #expect(ShortcutProblem.refused.label == "Not possible")
  }

  @Test func gives_the_keys_back_while_one_is_typed() {
    let hotKeys = FakeHotKeys()
    let store = PreferencesStore(storage: MemoryStorage())
    let key = GlobalKeys(hotKeys: hotKeys, store: store)
    #expect(key.set(commandE, for: .line) == nil)
    key.pause()
    #expect(hotKeys.actions.isEmpty)
    hotKeys.changed()
    #expect(hotKeys.actions.isEmpty)
    let listening = key.listen(with: .command) { _, _ in }
    #expect(hotKeys.listening == .command)
    listening.release()
    key.resume()
    #expect(hotKeys.actions.keys.contains(commandE))
  }

  @Test func two_actions_never_share_a_shortcut() {
    let store = PreferencesStore(storage: MemoryStorage())
    let keys = GlobalKeys(hotKeys: FakeHotKeys(), store: store)
    #expect(keys.set(commandE, for: .clipboard) == nil)
    #expect(keys.set(commandE, for: .line) == .usedHere)
    #expect(store.current.shortcuts[.line]?.label == "⌥Space")
  }
}
