import AppKit
import OpenthatCore
import OpenthatInterface
import Testing

@testable import OpenthatSystem

/// With clipboards of their own. The one of the user is never touched.
@Suite(.serialized)
struct PasteboardTests {
  private final class Desk {
    let pasteboard = NSPasteboard.withUniqueName()
    var front: String? = "com.example.editor"
    private(set) lazy var watch = PasteboardWatch(
      pasteboard: pasteboard, front: { [unowned self] in front })
    isolated deinit { pasteboard.releaseGlobally() }

    func put(_ text: String, marks: [String] = []) {
      pasteboard.clearContents()
      pasteboard.setString(text, forType: .string)
      for mark in marks { pasteboard.setData(Data(), forType: .init(mark)) }
    }
  }

  @Test func sees_each_copy_once() {
    let desk = Desk()
    #expect(desk.watch.look(leavingOut: []) == nil)
    desk.put("one")
    let found = desk.watch.look(leavingOut: [])
    #expect(found?.text == "one" && found?.source == "com.example.editor")
    #expect(desk.watch.look(leavingOut: []) == nil)
  }

  @Test func leaves_what_is_marked_or_from_a_program_that_is_left_out() {
    let desk = Desk()
    for mark in ClipRules.markers {
      desk.put("secret", marks: [mark])
      #expect(desk.watch.look(leavingOut: []) == nil, "\(mark)")
    }
    desk.front = "com.example.bank"
    desk.put("secret")
    #expect(desk.watch.look(leavingOut: ["com.example.bank"]) == nil)
    // Somebody copies there and is in another program before the next look.
    _ = desk.watch.look(leavingOut: [])
    desk.put("secret")
    desk.front = "com.example.editor"
    #expect(desk.watch.look(leavingOut: ["com.example.bank"]) == nil)
    desk.put("fine")
    #expect(desk.watch.look(leavingOut: ["com.example.bank"])?.text == "fine")
  }

  @Test func every_form_survives_the_way_back() throws {
    let desk = Desk()
    let paster = SystemPaster(pasteboard: desk.pasteboard)
    let picture = try #require(NSBitmapImageRep(data: try tiff()))
    let png = try #require(picture.representation(using: .png, properties: [:]))
    let copies = [
      Copied(
        forms: [
          .text: Data("a".utf8), .rich: Data("{\\rtf1 a}".utf8), .page: Data("<b>a</b>".utf8),
        ], source: desk.front),
      Copied(
        forms: [.files: Data("file:///tmp/a%20b.txt\nfile:///tmp/c.txt".utf8)], source: desk.front),
      Copied(forms: [.picture: png], source: desk.front),
    ]
    for copied in copies {
      #expect(paster.copy(copied))
      #expect(desk.watch.look(leavingOut: []) == copied)
    }
  }

  private func tiff() throws -> Data {
    let image = NSImage(size: NSSize(width: 4, height: 3), flipped: false) { area in
      NSColor.red.setFill()
      area.fill()
      return true
    }
    return try #require(image.tiffRepresentation)
  }

  @Test func a_picture_in_another_format_is_kept_as_png() throws {
    let desk = Desk()
    desk.pasteboard.clearContents()
    desk.pasteboard.setData(try tiff(), forType: .tiff)
    let found = try #require(desk.watch.look(leavingOut: []))
    #expect(found.forms[.picture]?.starts(with: [0x89, 0x50, 0x4E, 0x47]) == true)
    #expect(try #require(found.size).width >= 4)
  }

  @Test func an_answer_of_the_calculator_is_no_copy_of_the_user() {
    let desk = Desk()
    #expect(SystemClipboard(pasteboard: desk.pasteboard).write("42"))
    #expect(desk.pasteboard.string(forType: .string) == "42")
    #expect(desk.watch.look(leavingOut: []) == nil)
  }

  @Test func watches_until_it_is_stopped() async throws {
    let desk = Desk()
    desk.put("before")
    var found: [String] = []
    desk.watch.start(leavingOut: { [] }, copied: { found.append($0.text ?? "") })
    desk.put("during")
    let end = Date(timeIntervalSinceNow: 60)
    while found.isEmpty, Date.now < end { try await Task.sleep(for: .milliseconds(20)) }
    #expect(found == ["during"])
    desk.watch.stop()
    desk.put("after")
    try await Task.sleep(for: .seconds(2))
    #expect(found == ["during"])
  }
}
