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

  @Test func takes_a_copy_back_when_its_mark_comes_after_the_text() throws {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    desk.put("hunter2")
    #expect(desk.watch.look(leavingOut: [])?.text == "hunter2")
    #expect(desk.watch.late() == nil)
    desk.pasteboard.setData(Data(), forType: .init(try #require(ClipRules.markers.first)))
    #expect(desk.watch.look(leavingOut: []) == nil)
    #expect(desk.watch.late()?.text == "hunter2")
    #expect(desk.watch.late() == nil)
  }

  @Test func does_not_take_back_what_came_after_it() {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    desk.put("first")
    _ = desk.watch.look(leavingOut: [])
    desk.put("second", marks: ["org.nspasteboard.ConcealedType"])
    #expect(desk.watch.look(leavingOut: []) == nil)
    #expect(desk.watch.late() == nil)
  }

  @Test func reads_the_marks_again_after_the_contents() throws {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    let marker = try #require(ClipRules.markers.first)
    // The program writes its text, and the mark a moment after it was read.
    desk.watch.afterReading = { desk.pasteboard.setData(Data(), forType: .init(marker)) }
    desk.put("hunter2")
    #expect(desk.watch.look(leavingOut: []) == nil)
  }

  @Test func drops_what_was_read_when_another_copy_came_in_between() {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    desk.watch.afterReading = { desk.put("another") }
    desk.put("first")
    #expect(desk.watch.look(leavingOut: []) == nil)
    desk.watch.afterReading = {}
    // The other one is seen at the next look, with its own marks.
    #expect(desk.watch.look(leavingOut: [])?.text == "another")
    desk.put("third")
    #expect(desk.watch.look(leavingOut: [])?.text == "third")
  }

  @Test func asks_for_no_other_form_once_one_is_too_large() {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    desk.put(String(repeating: "x", count: Copied.mostBytes + 1))
    desk.pasteboard.setData(Data("{\\rtf1 a}".utf8), forType: .rtf)
    desk.pasteboard.setString("<b>a</b>", forType: .html)
    #expect(desk.watch.look(leavingOut: []) == nil)
    #expect(desk.watch.asked == ["public.utf8-plain-text"])
    // One that fits is read in every form, and a picture only when there is no text.
    desk.put("fits")
    #expect(desk.watch.look(leavingOut: [])?.text == "fits")
    #expect(desk.watch.asked == ["public.utf8-plain-text", "public.rtf", "public.html"])
  }

  @Test func lets_go_of_a_large_copy_at_once() {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    func put() {
      desk.put(String(repeating: "x", count: 150_000_000))
      let page = String(repeating: "y", count: 40_000_000)
      desk.pasteboard.setString(page, forType: .html)
    }
    put()
    let before = Footprint.now
    #expect(desk.watch.look(leavingOut: []) == nil)
    let after = Footprint.now
    // The system keeps the one form that was fetched until the next copy, and this program no other.
    #expect(after - before < 170_000_000, "\(before / 1_000_000) MB, then \(after / 1_000_000) MB")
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
    #expect(paster.copy(copies[0]))
    #expect(desk.pasteboard.string(forType: .string) == "a")
    #expect(desk.pasteboard.data(forType: .rtf) == Data("{\\rtf1 a}".utf8))
    #expect(desk.pasteboard.data(forType: .html) == Data("<b>a</b>".utf8))
    #expect(paster.copy(copies[1]))
    let names = (desk.pasteboard.pasteboardItems ?? []).compactMap { $0.string(forType: .fileURL) }
    #expect(names == ["file:///tmp/a%20b.txt", "file:///tmp/c.txt"])
    #expect(paster.copy(copies[2]))
    #expect(desk.pasteboard.data(forType: .png) == png)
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

  /// A copy that is pasted is put on the clipboard by this program, and that must not make it a new copy: one that was
  /// deleted a moment after it was pasted would come back.
  @Test func a_copy_that_is_pasted_is_no_new_copy() {
    let desk = Desk()
    _ = desk.watch.look(leavingOut: [])
    let paster = SystemPaster(pasteboard: desk.pasteboard)
    #expect(paster.copy(Copied(forms: [.text: Data("pasted".utf8)], source: desk.front)))
    #expect(desk.watch.look(leavingOut: []) == nil)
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
    desk.watch.start(
      leavingOut: { [] }, copied: { found.append($0.text ?? "") }, withdrawn: { _ in })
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

enum Footprint {
  static var now: Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    // SAFETY: the structure is the one that the flavour asks for, and the count is its size.
    let status = withUnsafeMutablePointer(to: &info) {
      unsafe $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        unsafe task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return status == KERN_SUCCESS ? Int(info.phys_footprint) : 0
  }
}
