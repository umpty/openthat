import AppKit
import OpenthatInterface
import Testing

@testable import OpenthatSystem

struct KeyboardTests {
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
