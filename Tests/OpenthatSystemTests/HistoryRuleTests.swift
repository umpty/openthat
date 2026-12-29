import AppKit
import OpenthatCore
import OpenthatInterface
import Testing

@testable import OpenthatSystem

/// What the user copied stays in the history until the user removes it or it is too old. What this program writes on the
/// clipboard itself changes the order and nothing else, and only a copy that the user deleted is held off.
@Suite(.serialized)
struct HistoryRuleTests {
  private final class Rig {
    let pasteboard = NSPasteboard.withUniqueName()
    let folder = FileManager.default.temporaryDirectory.appending(path: "openthat-\(UUID())")
    let store: ClipStore
    private(set) lazy var watch = PasteboardWatch(
      pasteboard: pasteboard, front: { "com.example.editor" })
    private(set) lazy var paster = SystemPaster(pasteboard: pasteboard)
    private(set) lazy var answers = SystemClipboard(pasteboard: pasteboard)
    var now = Date(timeIntervalSince1970: 1_798_000_000)
    /// What the watcher handed over, and that the user did not delete.
    var expected: Set<String> = []
    var deleted: Set<String> = []
    private var added: String?

    init() {
      store = ClipStore(folder: folder.appending(path: "clipboard"))
      _ = watch.look(leavingOut: [])
    }

    isolated deinit {
      pasteboard.releaseGlobally()
      try? FileManager.default.removeItem(at: folder)
    }

    var titles: [String] { get async { await store.clips.map(\.title) } }

    /// What the watcher does every time it looks.
    func cycle() async throws {
      now += 1
      if let found = watch.look(leavingOut: []) {
        try await store.add(found, at: now)
        if let title = await store.clips.first?.title {
          expected.insert(title)
          deleted.remove(title)
          added = title
        }
      }
      if let late = watch.late() {
        try await store.remove(copy: late)
        if let added { expected.remove(added) }
      }
    }

    func copy(_ text: String) {
      pasteboard.clearContents()
      pasteboard.setString(text, forType: .string)
    }

    func copy(picture: Data) {
      pasteboard.clearContents()
      pasteboard.setData(picture, forType: .png)
    }

    func copy(file: String) {
      pasteboard.clearContents()
      let item = NSPasteboardItem()
      item.setString("file:///tmp/\(file)", forType: .fileURL)
      item.setString(file, forType: .string)
      pasteboard.writeObjects([item])
    }

    /// Return in the history.
    func paste(_ title: String) async throws {
      guard let clip = await store.clips.first(where: { $0.title == title }),
        let copied = await store.contents(of: clip.id)
      else { return }
      #expect(paster.copy(copied))
      now += 1
      try await store.use(clip.id, at: now)
    }

    func delete(_ title: String) async throws {
      guard let clip = await store.clips.first(where: { $0.title == title }) else { return }
      try await store.remove(clip.id)
      expected.remove(title)
      deleted.insert(title)
    }

    func check(_ what: String) async {
      let now = Set(await titles)
      #expect(expected.isSubset(of: now), "\(what): lost \(expected.subtracting(now))")
      #expect(now.isDisjoint(with: deleted), "\(what): back \(now.intersection(deleted))")
    }
  }

  private func picture() throws -> Data {
    let image = NSImage(size: NSSize(width: 17, height: 16), flipped: false) { area in
      NSColor.blue.setFill()
      area.fill()
      return true
    }
    let tiff = try #require(image.tiffRepresentation)
    let bitmap = try #require(NSBitmapImageRep(data: tiff))
    return try #require(bitmap.representation(using: .png, properties: [:]))
  }

  @Test func the_latest_copy_stays_when_it_is_pasted_again() async throws {
    let rig = Rig()
    for round in 0..<8 {
      rig.copy("latest copy \(round)")
      try await rig.cycle()
      try await rig.paste("latest copy \(round)")
      try await rig.cycle()
      try await rig.cycle()
      await rig.check("round \(round)")
    }
    let count = await rig.titles.count
    #expect(count == 8)
  }

  @Test func the_latest_text_stays_when_an_older_picture_is_pasted() async throws {
    let rig = Rig()
    rig.copy(picture: try picture())
    try await rig.cycle()
    rig.copy("the latest text")
    try await rig.cycle()
    let title = try #require(await rig.titles.last)
    try await rig.paste(title)
    try await rig.cycle()
    let after = await rig.titles
    #expect(after.contains("the latest text") && after.count == 2)
    await rig.check("picture")
  }

  @Test func a_copied_file_stays_when_an_answer_is_copied() async throws {
    let rig = Rig()
    rig.copy(file: "lease.pdf")
    try await rig.cycle()
    #expect(rig.answers.write("42"))
    try await rig.cycle()
    #expect(rig.answers.write("62"))
    try await rig.cycle()
    let one = await rig.titles
    #expect(one.count == 1 && one.first?.contains("lease.pdf") == true)
    rig.copy("a text")
    try await rig.cycle()
    #expect(rig.answers.write("42"))
    try await rig.cycle()
    await rig.check("answers")
    let two = await rig.titles
    #expect(two.count == 2)
  }

  @Test func a_copy_that_is_not_there_to_be_looked_at_twice_stays() async throws {
    let rig = Rig()
    rig.copy("same text")
    try await rig.cycle()
    // The same text copied again, and pasted at once, with no look between.
    rig.copy("same text")
    try await rig.paste("same text")
    try await rig.cycle()
    try await rig.cycle()
    let same = await rig.titles
    #expect(same == ["same text"])
  }

  @Test func whatever_is_done_in_any_order_loses_nothing_the_user_copied() async throws {
    let rig = Rig()
    var random = SystemRandomNumberGenerator()
    let png = try picture()
    var late = 0
    for step in 0..<400 {
      switch Int.random(in: 0..<9, using: &random) {
      case 0, 1: rig.copy("text \(Int.random(in: 0..<6, using: &random))")
      case 2: rig.copy(picture: png)
      case 3: rig.copy(file: "file\(Int.random(in: 0..<3, using: &random)).txt")
      case 4:
        if let title = await rig.titles.randomElement(using: &random) { try await rig.paste(title) }
      case 5: _ = rig.answers.write("\(Int.random(in: 0..<100, using: &random))")
      case 6:
        if let title = await rig.titles.randomElement(using: &random) {
          try await rig.delete(title)
        }
      case 7:
        late += 1
        rig.copy("secret \(late)")
        try await rig.cycle()
        rig.pasteboard.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        try await rig.cycle()
      default: break
      }
      // Sometimes several things happen between two looks.
      if Bool.random(using: &random) { try await rig.cycle() }
      if step.isMultiple(of: 10) { try await rig.cycle() }
      await rig.check("step \(step)")
      let titles = await rig.titles
      #expect(!titles.contains { $0.hasPrefix("secret") }, "step \(step): \(titles)")
    }
  }
}
