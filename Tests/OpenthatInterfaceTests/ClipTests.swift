import AppKit
import OpenthatCore
import OpenthatInterface
import Testing

/// A history on a Mac of its own.
final class Drawer {
  let mac = FakeMac()
  let store = PreferencesStore(storage: MemoryStorage())
  let history: History
  let model: ClipModel
  let view: ClipView
  private(set) var finishes = 0

  init(_ copies: [Copied] = []) async {
    let around = mac.surroundings
    history = History(around: around, preferences: store)
    model = ClipModel(around: around, history: history)
    view = ClipView(model: model)
    model.finished = { [weak self] in self?.finishes += 1 }
    store.update { $0.keepsClipboard = true }
    history.update()
    for copied in copies {
      mac.now += 60
      mac.copied?(copied)
    }
    await history.isDone()
    model.clear()
    await model.isLoaded()
  }

  isolated deinit { try? FileManager.default.removeItem(at: mac.folder) }

  var titles: [String] { model.clips.map(\.title) }
  func done() async {
    await history.isDone()
    await model.isLoaded()
  }
}

struct ClipTests {
  @Test func a_copy_that_was_used_goes_to_the_top() async {
    let drawer = await Drawer([copy("one"), copy("two"), copy("three")])
    #expect(drawer.titles == ["three", "two", "one"])
    drawer.model.move(by: 2)
    drawer.mac.now += 60
    await drawer.model.use()
    await drawer.done()
    #expect(drawer.titles == ["one", "three", "two"])
  }

  @Test func takes_back_a_copy_that_gets_a_mark_for_a_secret_afterwards() async {
    let drawer = await Drawer([copy("keep"), copy("hunter2")])
    #expect(drawer.titles == ["hunter2", "keep"])
    drawer.mac.withdrawn?(copy("hunter2"))
    await drawer.done()
    #expect(drawer.titles == ["keep"])
  }

  @Test func finds_what_was_copied_by_any_word() async {
    let drawer = await Drawer([
      copy("Dock 4, gate opens at 07:30"), copy("https://example.org/tide-table"),
      copy("Größe des Tors"), Copied(forms: [.picture: Data([1])], size: (1280, 860)),
    ])
    #expect(drawer.titles.count == 4 && drawer.titles.first == "Picture, 1280 x 860")
    for (text, found) in [
      ("GATE dock", ["Dock 4, gate opens at 07:30"]), ("tide", ["https://example.org/tide-table"]),
      ("grosse", ["Größe des Tors"]), ("gross dock", []), ("große tors", ["Größe des Tors"]),
      ("picture", ["Picture, 1280 x 860"]),
    ] {
      drawer.model.type(text)
      #expect(drawer.titles == found, "\(text)")
    }
  }

  @Test func copies_and_pastes_only_with_permission() async {
    let drawer = await Drawer([copy("one"), copy("two")])
    drawer.model.move(by: 1)
    #expect(!drawer.model.pastes)
    await drawer.model.use()
    #expect(drawer.mac.written?.text == "one" && drawer.mac.pastes == 0 && drawer.finishes == 1)
    drawer.model.allowPasting()
    #expect(drawer.mac.asks == ["asked"])
    drawer.mac.isAllowed = true
    await drawer.model.use()
    #expect(drawer.mac.pastes == 1 && drawer.finishes == 2)
    drawer.mac.refusesClipboard = true
    await drawer.model.use()
    #expect(drawer.model.problem == "Could not copy" && drawer.finishes == 2)
    #expect(drawer.mac.pastes == 1)
  }

  @Test func deleting_goes_on_with_the_next_one() async {
    let drawer = await Drawer([copy("one"), copy("two"), copy("three")])
    drawer.model.move(by: 1)
    drawer.model.remove()
    await drawer.done()
    #expect(drawer.titles == ["three", "one"] && drawer.model.clip?.title == "one")
    #expect(drawer.model.contents?.text == "one")
    drawer.model.remove()
    await drawer.done()
    #expect(drawer.model.clip?.title == "three")
    drawer.model.remove()
    await drawer.done()
    #expect(drawer.model.clip == nil && drawer.model.contents == nil)
    drawer.model.remove()
    await drawer.model.use()
    #expect(drawer.finishes == 0)
  }

  @Test func says_when_a_copy_is_gone_or_cannot_be_deleted() async throws {
    let drawer = await Drawer([copy("one")])
    let folder = drawer.mac.folder.appending(path: "clipboard")
    let file = try #require(
      try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .first { $0.pathExtension == "clip" })
    try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
    drawer.model.remove()
    await drawer.done()
    #expect(drawer.model.problem == "Could not change the history" && drawer.history.hasFailed)
    try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path)
    drawer.mac.copied?(copy("two"))
    await drawer.done()
    #expect(!FileManager.default.fileExists(atPath: file.path) && !drawer.history.hasFailed)
    for name in try FileManager.default.contentsOfDirectory(atPath: folder.path)
    where name.hasSuffix(".clip") {
      try FileManager.default.removeItem(at: folder.appending(path: name))
    }
    await drawer.model.use()
    #expect(drawer.model.problem == "No longer there" && drawer.mac.written == nil)
  }

  @Test func keeps_nothing_until_that_is_wanted() async {
    let drawer = await Drawer([copy("one")])
    #expect(drawer.mac.copied != nil)
    drawer.store.update { $0.leftOut = ["com.example.bank"] }
    #expect(drawer.mac.leavingOut?() == ["com.example.bank"])
    drawer.store.update { $0.keepsClipboard = false }
    drawer.history.update()
    #expect(drawer.mac.copied == nil)
  }

  @Test func forgets_after_the_days_that_were_chosen() async {
    let drawer = await Drawer([copy("one")])
    drawer.mac.now += 8 * 24 * 3600
    drawer.mac.copied?(copy("two"))
    drawer.history.update()
    await drawer.history.isDone()
    #expect(drawer.history.clips.count == 2)
    drawer.store.update { $0.clipboardDays = 7 }
    drawer.history.update()
    await drawer.history.isDone()
    #expect(drawer.history.clips.map(\.title) == ["two"])
    drawer.history.removeAll()
    await drawer.history.isDone()
    #expect(drawer.history.clips.isEmpty)
  }

  @Test func keys_do_what_the_foot_says() async throws {
    let drawer = await Drawer([copy("one"), copy("two")])
    func press(_ key: String) throws -> Bool {
      let event = try #require(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
          context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
          keyCode: 0))
      return drawer.view.performKeyEquivalent(with: event)
    }
    let isUsed = try press("\u{7F}")
    #expect(isUsed)
    await drawer.done()
    #expect(drawer.titles == ["one"])
    let isOther = try press("j")
    #expect(!isOther)
    let view = drawer.view
    #expect(
      view.control(
        view.field, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline)))
    while drawer.finishes == 0 { await Task.yield() }
    #expect(drawer.mac.written?.text == "one")
  }

  private func scene() throws -> Data {
    let picture = try #require(NSBitmapImageRep.empty(400))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
    for (place, brightness) in [0.35, 0.5, 0.65, 0.8].enumerated() {
      NSColor(hue: 0.55, saturation: 0.4, brightness: brightness, alpha: 1).setFill()
      NSRect(x: 0, y: place * 100, width: 400, height: 100).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return try #require(picture.representation(using: .png, properties: [:]))
  }

  @Test func draws_every_kind() async throws {
    let long = (1...80).map { "Line \($0) of a text that somebody copied from a manual." }
    let drawer = await Drawer([
      copy(long.joined(separator: "\n"), nil),
      Copied(
        forms: [.files: Data("file:///Users/sam/Documents/lease-2027.pdf".utf8)],
        source: "com.example.unknown"),
      Copied(
        forms: [.picture: try scene()], size: (400, 400), source: "com.example.letterbox"),
      copy("https://example.org/tide-table"), copy("Dock 4, gate opens at 07:30"),
    ])
    func draw(_ name: String) async throws {
      await drawer.done()
      for isDark in [false, true] {
        let window = Pictures.window(drawer.view, dark: isDark)
        try Pictures.draw(window, "clipboard-\(name)-\(isDark ? "dark" : "light")")
        window.contentView = nil
      }
    }
    try await draw("text")
    drawer.model.move(by: 2)
    try await draw("picture")
    drawer.mac.isAllowed = true
    drawer.model.move(by: 1)
    try await draw("file")
    drawer.model.move(by: 1)
    try await draw("long")
    drawer.model.type("nowhere")
    try await draw("nothing")
    #expect(!drawer.view.rowViews.contains { !$0.isHidden })
  }
}
