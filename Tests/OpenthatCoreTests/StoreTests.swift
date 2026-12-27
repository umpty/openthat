import Foundation
import Testing

@testable import OpenthatCore

struct Scratch: ~Copyable {
  let folder = FileManager.default.temporaryDirectory.appending(
    path: "openthat-\(UUID().uuidString)")
  init() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }
  deinit { try? FileManager.default.removeItem(at: folder) }

  func permissions(_ file: URL) throws -> Int {
    try #require(
      FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int)
  }
}

struct DocumentTests {
  @Test func only_its_user_can_read_it() throws {
    let scratch = try Scratch()
    let folder = scratch.folder.appending(path: "store")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
    let document = Document<[String]>("list.json", in: folder)
    #expect(document.read() == nil)
    for value in [["a"], ["b", "c"]] {
      try document.write(value)
      #expect(document.read() == value)
      #expect(try scratch.permissions(document.file) == 0o600)
    }
    #expect(try scratch.permissions(folder) == 0o700)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["list.json"])
    try document.remove()
    try document.remove()
    #expect(document.read() == nil)
  }

  @Test func keeps_what_it_cannot_read_apart() throws {
    let scratch = try Scratch()
    let document = Document<[String]>("list.json", in: scratch.folder)
    try Data("not a list".utf8).write(to: document.file)
    #expect(document.read() == nil)
    try document.write(["new"])
    let aside = document.file.appendingPathExtension("unreadable")
    #expect(try String(contentsOf: aside, encoding: .utf8) == "not a list")
  }

  @Test func does_not_read_a_file_without_end() throws {
    let scratch = try Scratch()
    let document = Document<[String]>("list.json", in: scratch.folder)
    try Data(repeating: 32, count: Document<[String]>.usualBytes + 1).write(to: document.file)
    #expect(document.read() == nil)
  }

  @Test func never_writes_what_it_would_not_read() throws {
    let scratch = try Scratch()
    let document = Document<[String]>("list.json", in: scratch.folder, mostBytes: 100)
    try document.write(["small"])
    #expect(throws: (any Error).self) {
      try document.write([String(repeating: "a", count: 100)])
    }
    #expect(document.read() == ["small"])
  }

  @Test func says_when_it_could_not_write() throws {
    let scratch = try Scratch()
    let file = scratch.folder.appending(path: "file")
    try Data().write(to: file)
    #expect(throws: (any Error).self) { try Document<[String]>("a", in: file).write([]) }
  }
}

struct ShownTests {
  @Test(arguments: [
    ("report.pdf", "report.pdf"), ("a\nb\t c", "a b c"), ("\u{202E}fdp.exe", "fdp.exe"),
    ("a\u{1B}[31mred", "a [31mred"), ("  x  ", "x"), ("Toegangs\u{AD}scherm", "Toegangsscherm"),
    ("\u{200B}", ""), ("日本 語", "日本 語"),
  ])
  func makes_one_honest_line(_ text: String, _ expected: String) {
    #expect(Shown.line(text) == expected)
  }

  @Test func ends_a_very_long_text() {
    #expect(Shown.line(String(repeating: "a", count: 100_000)).count == 300)
  }
}

final class MemoryStorage: PreferencesStorage {
  var values: [String: Any] = [:]
  func object(forKey key: String) -> Any? { values[key] }
  func set(_ value: Any?, forKey key: String) { values[key] = value }
}

@MainActor
struct PreferencesTests {
  @Test func remembers_every_choice() {
    let storage = MemoryStorage()
    let store = PreferencesStore(storage: storage)
    #expect(store.isNew && store.current == Preferences())
    #expect(store.current.shortcuts[.line]?.label == "⌥Space")
    var changes = 0
    store.changed = { changes += 1 }
    store.start()
    store.update {
      $0.shortcuts[.clipboard] = Shortcut(
        keyCode: 3, character: "f", modifiers: [.control, .command])
      $0.isInMenuBar = false
      $0.findsFiles = false
      $0.findsSettings = false
      $0.keepsClipboard = true
      $0.clipboardDays = 7
      $0.leftOut = ["com.example.bank"]
    }
    store.update { _ in }
    #expect(changes == 1)
    let again = PreferencesStore(storage: storage)
    #expect(!again.isNew && again.current == store.current)
    again.update { $0.shortcuts[.line] = nil }
    #expect(PreferencesStore(storage: storage).current.shortcuts[.line] == nil)
  }

  @Test func a_value_that_is_wrong_falls_back_alone() {
    let storage = MemoryStorage()
    storage.values = [
      "shortcut.line": Data("x".utf8), "clipboardDays": -3, "leftOut": 1, "isInMenuBar": "yes?",
      "findsFiles": false, "findsSettings": 7.5,
    ]
    let preferences = PreferencesStore(storage: storage).current
    #expect(preferences.shortcuts == Preferences().shortcuts)
    #expect(preferences.clipboardDays == 30 && preferences.leftOut.isEmpty)
    #expect(preferences.isInMenuBar && !preferences.findsFiles)
  }

  @Test func a_shortcut_without_a_modifier_is_not_taken() throws {
    let storage = MemoryStorage()
    storage.values = [
      "shortcut.line": try JSONEncoder().encode(
        Shortcut(keyCode: 0, character: "a", modifiers: .shift))
    ]
    #expect(PreferencesStore(storage: storage).current.shortcuts == Preferences().shortcuts)
  }
}
