import Foundation
import Testing

@testable import OpenthatCore

private func copied(_ text: String, _ source: String? = nil) -> Copied {
  Copied(forms: [.text: Data(text.utf8)], source: source)
}

struct ClipTests {
  private func files(_ folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path).filter {
      $0.hasSuffix(".clip")
    }
  }

  /// Whether the text is anywhere in the folder.
  private func contains(_ folder: URL, _ text: String) throws -> Bool {
    for name in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
      let data = (try? Data(contentsOf: folder.appending(path: name))) ?? Data()
      if data.range(of: Data(text.utf8)) != nil { return true }
    }
    return false
  }

  @Test func knows_what_was_copied() throws {
    let link = try #require(copied("https://example.org/a?b=c").clip(at: now))
    #expect(link.kind == .link && link.title == "https://example.org/a?b=c")
    #expect(try #require(copied("see https://example.org").clip(at: now)).kind == .text)
    #expect(try #require(copied("a\n\n  b").clip(at: now)).title == "a b")
    #expect(copied(" \n").clip(at: now) == nil && Copied(forms: [:]).clip(at: now) == nil)
    let picture = Copied(forms: [.picture: Data([1])], size: (1280, 860)).clip(at: now)
    #expect(picture?.title == "Picture, 1280 x 860")
    let files = Copied(forms: [
      .files: Data("file:///a/b%20c.txt\nfile:///d.pdf".utf8), .text: Data("b c.txt".utf8),
    ])
    #expect(files.files.map(\.path) == ["/a/b c.txt", "/d.pdf"])
    #expect(files.clip(at: now)?.title == "b c.txt and 1 more")
  }

  @Test func keeps_the_newest_first_in_every_form() async throws {
    let scratch = try Scratch()
    let folder = scratch.folder.appending(path: "clipboard")
    let store = ClipStore(folder: folder)
    var rich = copied("one", "com.example.editor")
    rich.forms[.rich] = Data("{\\rtf1 one}".utf8)
    try await store.add(rich, at: now)
    try await store.add(copied("two"), at: now + 1)
    #expect(await store.clips.map(\.title) == ["two", "one"])
    try await store.add(rich, at: now + 2)
    let clips = await ClipStore(folder: folder).clips
    #expect(clips.map(\.title) == ["one", "two"] && clips[0].date == now + 2)
    #expect(await store.contents(of: clips[0].id) == rich)
    #expect(try scratch.permissions(folder) == 0o700)
    for name in try files(folder) {
      #expect(try scratch.permissions(folder.appending(path: name)) == 0o600)
    }
    #expect(
      try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
  }

  @Test func what_is_deleted_is_gone_from_the_disk() async throws {
    let scratch = try Scratch()
    let folder = scratch.folder.appending(path: "clipboard")
    let store = ClipStore(folder: folder)
    for text in ["first secret", "second", "third"] { try await store.add(copied(text), at: now) }
    #expect(try contains(folder, "first secret"))
    let first = try #require(await store.clips.last)
    try await store.remove(first.id)
    #expect(try !contains(folder, "first secret") && files(folder).count == 2)
    #expect(await store.contents(of: first.id) == nil)
    try await store.removeAll()
    #expect(try !contains(folder, "second") && files(folder).isEmpty)
    #expect(await ClipStore(folder: folder).clips.isEmpty)
  }

  @Test func a_copy_that_turns_out_to_be_a_secret_is_gone_from_the_disk() async throws {
    let scratch = try Scratch()
    let folder = scratch.folder.appending(path: "clipboard")
    let store = ClipStore(folder: folder)
    let secret = Copied(forms: [
      .text: Data("late secret".utf8), .rich: Data("{\\rtf1 late secret}".utf8),
    ])
    try await store.add(copied("fine"), at: now)
    try await store.add(secret, at: now)
    try await store.remove(copy: Copied(forms: [.text: Data("late secret".utf8)]))
    #expect(try !contains(folder, "late secret") && contains(folder, "fine"))
    #expect(try await store.clips.count == 1 && files(folder).count == 1)
  }

  /// A copy that is deleted is gone from the disk a moment later, whatever came before it, in any order.
  @Test func deleting_never_leaves_its_text_behind() async throws {
    let scratch = try Scratch()
    let folder = scratch.folder.appending(path: "clipboard")
    let store = ClipStore(folder: folder, mostClips: 12)
    var random = SystemRandomNumberGenerator()
    let texts = (0..<30).map { "secret number \($0) of the day" }
    for round in 0..<600 {
      let text = texts[Int.random(in: 0..<texts.count, using: &random)]
      switch Int.random(in: 0..<4, using: &random) {
      case 0, 1:
        try await store.add(copied(text), at: now.addingTimeInterval(Double(round)))
      case 2:
        let both = Copied(forms: [.text: Data(text.utf8), .rich: Data("{\\rtf1 \(text)}".utf8)])
        try await store.add(both, at: now.addingTimeInterval(Double(round)))
      default:
        guard let clip = await store.clips.randomElement(using: &random) else { continue }
        let gone = texts.first { clip.title == $0 } ?? clip.title
        try await store.remove(clip.id)
        let alive = await store.clips.map(\.title)
        #expect(try !contains(folder, gone) || alive.contains(gone), "\(gone) after round \(round)")
      }
    }
    for clip in await store.clips { try await store.remove(clip.id) }
    for text in texts { #expect(try !contains(folder, text), "\(text) at the end") }
  }

  @Test func old_and_stray_things_go() async throws {
    let scratch = try Scratch()
    let store = ClipStore(folder: scratch.folder)
    try await store.add(copied("old"), at: now - 100)
    try await store.add(copied("new"), at: now)
    try await store.add(copied("lost"), at: now)
    let lost = try #require(await store.clips.first)
    try FileManager.default.removeItem(
      at: scratch.folder.appending(path: "\(lost.id.uuidString).clip"))
    try Data("stray".utf8).write(to: scratch.folder.appending(path: "\(UUID().uuidString).clip"))
    try await store.tidy(olderThan: now - 50)
    #expect(await store.clips.map(\.title) == ["new"])
    #expect(try files(scratch.folder).count == 1 && !contains(scratch.folder, "stray"))
  }

  @Test func an_index_that_cannot_be_read_leaves_nothing_behind() async throws {
    let scratch = try Scratch()
    let store = ClipStore(folder: scratch.folder)
    try await store.add(copied("hidden words"), at: now)
    try Data("broken hidden words".utf8).write(to: scratch.folder.appending(path: "index.json"))
    let again = ClipStore(folder: scratch.folder)
    try await again.tidy(olderThan: now - 50)
    #expect(try !contains(scratch.folder, "hidden words"))
  }

  @Test func keeps_a_limited_number_and_size() async throws {
    let scratch = try Scratch()
    let most = 20
    let store = ClipStore(folder: scratch.folder, mostClips: most)
    for number in 0..<(most + 5) {
      try await store.add(copied("\(number)"), at: now + Double(number))
    }
    #expect(await store.clips.count == most)
    #expect(try files(scratch.folder).count == most)
    let huge = Copied(forms: [.text: Data(repeating: 65, count: Copied.mostBytes + 1)])
    try await store.add(huge, at: now + 5000)
    #expect(await store.clips.first?.title == "\(most + 4)")
  }

  @Test func a_full_history_of_the_worst_text_can_be_read_again() async throws {
    let scratch = try Scratch()
    let store = ClipStore(folder: scratch.folder)
    // A control character takes six bytes in JSON.
    let text = String(repeating: "\u{1}", count: Copied.mostText)
    for number in 0..<30 { try await store.add(copied("\(number)" + text), at: now) }
    let index = try Data(contentsOf: scratch.folder.appending(path: "index.json"))
    let whole = index.count / 30 * ClipStore.mostClips
    #expect(whole < ClipStore.mostClips * Copied.mostText * 8)
    #expect(await ClipStore(folder: scratch.folder).clips.count == 30)
  }

  @Test func an_index_with_impossible_sizes_does_no_harm() async throws {
    let scratch = try Scratch()
    let store = ClipStore(folder: scratch.folder)
    for text in ["one", "two"] { try await store.add(copied(text), at: now) }
    let index = scratch.folder.appending(path: "index.json")
    let text = try String(contentsOf: index, encoding: .utf8)
    let changed = text.replacingOccurrences(of: "\"bytes\":3", with: "\"bytes\":\(Int.max)")
    #expect(changed != text)
    try Data(changed.utf8).write(to: index)
    let again = ClipStore(folder: scratch.folder)
    try await again.add(copied("three"), at: now)
    #expect(await again.clips.count == 3)
  }

  @Test func never_keeps_what_is_marked_or_left_out() {
    func allows(_ types: [String], _ sources: Set<String>, _ leftOut: Set<String> = []) -> Bool {
      ClipRules.allows(types: types, sources: sources, leftOut: leftOut)
    }
    let text = "public.utf8-plain-text"
    #expect(allows([text], ["com.example.editor"]))
    for marker in ClipRules.markers { #expect(!allows([text, marker], []), "\(marker)") }
    #expect(!allows([text, ClipRules.own], []))
    #expect(!allows([text], ["com.example.editor", "com.apple.Passwords"]))
    #expect(!allows([text], ["com.example.bank"], ["com.example.bank"]))
  }
}
