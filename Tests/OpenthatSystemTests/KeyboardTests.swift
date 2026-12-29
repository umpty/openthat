import AppKit
import Carbon.HIToolbox
import OpenthatInterface
import Testing

@testable import OpenthatSystem

@Suite(.serialized) struct KeyboardTests {
  private func press(
    _ characters: String, _ code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []
  ) throws -> KeyPress? {
    SystemKeyboard.press(
      try #require(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
          context: nil, characters: characters, charactersIgnoringModifiers: characters,
          isARepeat: false, keyCode: code)))
  }

  /// While a password is typed on this machine every key counts as something else.
  @Test(.enabled(if: isWorker)) func knows_what_a_key_means() throws {
    #expect(try press("a") == .text("a") && press(";") == .text(";") && press(" ") == .text(" "))
    #expect(try press("€", 0, .option) == .text("€"))
    #expect(try press("\u{7F}", 51) == .erase && press("\u{7F}", 51, .option) == .other)
    #expect(try press("v", 9, .command) == .other && press("\r", 36) == .other)
    #expect(try press("\u{F702}", 123, .function) == .other && press("\t", 48) == .other)
  }

  /// What the system says of option and e is nothing, and of the e after it a plain e.
  @Test func an_accent_typed_with_two_keys_is_one_character() throws {
    let american = try #require(KeyboardMap.named("com.apple.keylayout.US"))
    SystemKeyboard.layout = { american }
    defer { SystemKeyboard.layout = { KeyboardMap.current } }
    #expect(try press("", 14, .option) == nil)
    #expect(try press("e", 14) == .text("é"))
    #expect(try press("e", 14) == .text("e"))
    #expect(try press("", 32, .option) == nil)
    #expect(try press(" ", 49) == .text("¨"))
    #expect(try press("", 14, .option) == nil)
    #expect(try press("\u{7F}", 51) == .erase)
    #expect(try press("e", 14) == .text("e"))
  }

  /// What is typed while macOS protects the keyboard is a password, so nothing of it is heard.
  @Test(.enabled(if: isWorker)) func hears_nothing_while_macos_protects_the_keyboard() throws {
    #expect(try press("a") == .text("a"))
    EnableSecureEventInput()
    defer { DisableSecureEventInput() }
    #expect(try press("a") == .other && press(";") == .other)
  }

  private final class Typed {
    var keys: [String] = []
    var flags: [CGEventFlags] = []
  }

  private func keyboard(
    _ pasteboard: NSPasteboard, isPassword: Bool, _ typed: Typed
  ) -> SystemKeyboard {
    let keyboard = SystemKeyboard(pasteboard: pasteboard)
    keyboard.isInPasswordField = { isPassword }
    keyboard.poster = { code, flags, text in
      typed.keys.append(text ?? "key \(code)")
      typed.flags.append(flags)
    }
    return keyboard
  }

  @Test func writes_nothing_into_a_password_field() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    pasteboard.setString("before", forType: .string)
    let typed = Typed()
    let insertion = Insertion(text: "Harbor Street 14", erasing: 3, back: 2)
    keyboard(pasteboard, isPassword: true, typed).insert(insertion)
    keyboard(pasteboard, isPassword: true, typed).insert(
      Insertion(text: String(repeating: "long ", count: 80), erasing: 3, back: 0))
    #expect(typed.keys.isEmpty && pasteboard.string(forType: .string) == "before")
    keyboard(pasteboard, isPassword: false, typed).insert(insertion)
    #expect(typed.keys == ["key 51", "key 51", "key 51", "Harbor Street 14", "key 123", "key 123"])
  }

  @Test func gives_the_clipboard_back_with_every_form_after_a_long_text() async throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let item = NSPasteboardItem()
    item.setString("before", forType: .string)
    item.setData(Data("{\\rtf1 before}".utf8), forType: .rtf)
    pasteboard.clearContents()
    pasteboard.writeObjects([item])
    let typed = Typed()
    keyboard(pasteboard, isPassword: false, typed).insert(
      Insertion(text: "one\ntwo", erasing: 0, back: 0))
    #expect(typed.flags == [.maskCommand])
    #expect(pasteboard.string(forType: .string) == "one\ntwo")
    try await Task.sleep(for: .seconds(1))
    #expect(pasteboard.string(forType: .string) == "before")
    #expect(pasteboard.data(forType: .rtf) == Data("{\\rtf1 before}".utf8))
  }

  /// What the user copied is in the history already, so giving it back to the clipboard is no new copy: one that was
  /// deleted from the history would come back.
  @Test func giving_the_clipboard_back_is_no_new_copy() async throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    pasteboard.setString("deleted from the history", forType: .string)
    let watch = PasteboardWatch(pasteboard: pasteboard, front: { "com.example.editor" })
    _ = watch.look(leavingOut: [])
    keyboard(pasteboard, isPassword: false, Typed()).insert(
      Insertion(text: "one\ntwo", erasing: 0, back: 0))
    try await Task.sleep(for: .seconds(1))
    #expect(pasteboard.string(forType: .string) == "deleted from the history")
    #expect(watch.look(leavingOut: []) == nil)
  }

  @Test func leaves_what_somebody_copied_meanwhile() async throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    pasteboard.setString("before", forType: .string)
    let typed = Typed()
    keyboard(pasteboard, isPassword: false, typed).insert(
      Insertion(text: "one\ntwo", erasing: 0, back: 0))
    pasteboard.clearContents()
    pasteboard.setString("newer", forType: .string)
    try await Task.sleep(for: .seconds(1))
    #expect(pasteboard.string(forType: .string) == "newer")
  }

  /// Otherwise a snippet with its own keyword in it would never end.
  @Test func does_not_hear_itself() throws {
    let source = try #require(CGEventSource(stateID: .privateState))
    let event = try #require(CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true))
    #expect(SystemKeyboard.press(try #require(NSEvent(cgEvent: event))) != nil)
    event.setIntegerValueField(.eventSourceUserData, value: SystemKeyboard.mark)
    #expect(SystemKeyboard.press(try #require(NSEvent(cgEvent: event))) == nil)
  }

  @Test func a_click_is_something_else() throws {
    let click = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    #expect(SystemKeyboard.press(click) == .other)
  }

  @Test func cuts_a_text_only_between_characters() {
    let text = "Größe 👨‍👩‍👧‍👦 and 👍🏽 " + String(repeating: "x", count: 40)
    let parts = SystemKeyboard.parts(text)
    #expect(parts.joined() == text && parts.count > 3)
    #expect(SystemKeyboard.parts("").isEmpty)
  }

  @Test func the_clipboard_gets_everything_back() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.clearContents()
    let item = NSPasteboardItem()
    item.setString("text", forType: .string)
    item.setData(Data([1, 2]), forType: .rtf)
    pasteboard.writeObjects([item])
    let before = SystemKeyboard.copy(of: pasteboard)
    pasteboard.clearContents()
    #expect(pasteboard.writeObjects(before))
    #expect(pasteboard.string(forType: .string) == "text")
    #expect(pasteboard.data(forType: .rtf) == Data([1, 2]))
  }
}

struct WindowTests {
  @Test func counts_from_the_top_of_the_first_screen() {
    // A second screen above the first one, of 900 points.
    let above = CGRect(x: 0, y: 900, width: 1920, height: 1055)
    #expect(
      SystemWindows.fromTop(above, 900) == CGRect(x: 0, y: -1055, width: 1920, height: 1055))
    let first = CGRect(x: 0, y: 70, width: 1440, height: 805)
    #expect(SystemWindows.fromTop(first, 900) == CGRect(x: 0, y: 25, width: 1440, height: 805))
  }
}
