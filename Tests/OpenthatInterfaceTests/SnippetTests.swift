import AppKit
import OpenthatCore
import OpenthatInterface
import SwiftUI
import Testing

struct SnippetTests {
  private final class Desk {
    let mac = FakeMac()
    let store = PreferencesStore(storage: MemoryStorage())
    let snippets: Snippets
    init(_ all: [Snippet] = []) {
      snippets = Snippets(around: mac.surroundings, preferences: store, pause: .milliseconds(10))
      snippets.replace(all)
      store.update { $0.expandsSnippets = true }
      snippets.update()
    }
    isolated deinit { try? FileManager.default.removeItem(at: mac.folder) }

    func written(_ count: Int) async -> [Insertion] {
      for _ in 0..<1000 where mac.keyboard.written.count < count { await Task.yield() }
      return mac.keyboard.written
    }
  }

  private let address = Snippet(name: "Address", keyword: ";ad", text: "Harbor Street 14")
  private let letter = Snippet(name: "Letter", keyword: "ltr", text: "Dear {cursor},\nbye")

  @Test func a_keyword_becomes_its_text() async {
    let desk = Desk([address, letter])
    desk.mac.keyboard.type("to ;ad and ltr ")
    #expect(
      await desk.written(2) == [
        Insertion(text: "Harbor Street 14", erasing: 3, back: 0),
        Insertion(text: "Dear ,\nbye ", erasing: 4, back: 6),
      ])
  }

  @Test func listens_only_when_it_is_wanted_allowed_and_useful() {
    let desk = Desk()
    #expect(desk.mac.keyboard.pressed == nil)
    desk.snippets.save(Snippet(name: "No keyword", keyword: "", text: "x"))
    #expect(desk.mac.keyboard.pressed == nil)
    desk.snippets.save(address)
    #expect(desk.mac.keyboard.pressed != nil)
    desk.mac.keyboard.isAllowed = false
    desk.snippets.update()
    #expect(desk.mac.keyboard.pressed == nil && !desk.snippets.isAllowed)
    desk.mac.keyboard.isAllowed = true
    desk.snippets.update()
    #expect(desk.mac.keyboard.pressed != nil)
    desk.store.update { $0.expandsSnippets = false }
    desk.snippets.update()
    #expect(desk.mac.keyboard.pressed == nil)
  }

  @Test func starts_by_itself_when_the_permission_is_given() async throws {
    let desk = Desk([address])
    desk.mac.keyboard.isAllowed = false
    desk.snippets.update()
    #expect(desk.mac.keyboard.pressed == nil)
    desk.mac.keyboard.isAllowed = true
    let end = Date(timeIntervalSinceNow: 60)
    while desk.mac.keyboard.pressed == nil, Date.now < end {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(desk.mac.keyboard.pressed != nil)
  }

  @Test func another_key_in_between_ends_a_keyword() async {
    let desk = Desk([address])
    desk.mac.keyboard.type(";a")
    desk.mac.keyboard.pressed?(.other)
    desk.mac.keyboard.type("d;x")
    desk.mac.keyboard.pressed?(.erase)
    desk.mac.keyboard.type("ad")
    #expect(await desk.written(1).count == 1)
  }

  @Test func is_found_in_the_line_and_written_into_the_program_in_front() async throws {
    let desk = await OpenthatInterfaceTests.Desk()
    let snippets = Snippets(around: desk.mac.surroundings, preferences: desk.store)
    snippets.replace([address, Snippet(name: "Paste", keyword: "", text: "<{clipboard}>")])
    desk.model.extras = [snippets]
    await desk.type(";ad")
    #expect(desk.chosen == "Address" && desk.model.rows.first?.detail == ";ad")
    await desk.model.open()
    #expect(desk.finishes == 1)
    #expect(
      desk.mac.keyboard.written == [Insertion(text: "Harbor Street 14", erasing: 0, back: 0)])
    desk.mac.keyboard.clipboard = "x"
    desk.mac.keyboard.isAllowed = false
    await desk.type("paste")
    await desk.model.open()
    #expect(desk.mac.clipboard == "<x>")
  }

  @Test func keeps_only_what_is_right() throws {
    let desk = Desk([address])
    desk.snippets.save(Snippet(name: "Twice", keyword: ";ad", text: "x"))
    #expect(desk.snippets.all == [address])
    var changed = address
    changed.text = "Quay 3"
    desk.snippets.save(changed)
    let again = Snippets(around: desk.mac.surroundings, preferences: desk.store)
    #expect(again.all == [changed])
    desk.snippets.remove(address.id)
    #expect(desk.snippets.all.isEmpty)
    try FileManager.default.removeItem(at: desk.mac.folder)
    try Data().write(to: desk.mac.folder)
    desk.snippets.save(address)
    #expect(desk.snippets.hasFailed && desk.snippets.all.isEmpty)
  }
}
