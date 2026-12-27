import AppKit
import Foundation
import OpenthatCore
import OpenthatInterface
import Testing

@testable import OpenthatSystem

/// Whether this machine is only there for tests, so that keys and files can be used for real.
nonisolated let isWorker =
  ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"

@Suite(.serialized)
struct SystemTests {
  private func scratch() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "openthat-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private func make(_ name: String, in folder: URL, _ information: [String: Any]) throws {
    let contents = folder.appending(path: "\(name).app/Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    let data = try PropertyListSerialization.data(
      fromPropertyList: information, format: .xml, options: 0)
    try data.write(to: contents.appending(path: "Info.plist"))
  }

  @Test func finds_applications_wherever_they_are() async throws {
    let folder = try scratch()
    defer { try? FileManager.default.removeItem(at: folder) }
    try make("Ledger", in: folder, ["CFBundleName": "Grootboek"])
    try make("Inner", in: folder.appending(path: "Tools/More"), [:])
    try make("Twin", in: folder, [:])
    try make("Twin", in: folder.appending(path: "Old"), [:])
    try make("Hidden", in: folder.appending(path: "Ledger.app/Contents/Helpers"), [:])
    try make("Too deep", in: folder.appending(path: "a/b/c/d"), [:])
    try FileManager.default.createSymbolicLink(
      at: folder.appending(path: "Second.app"),
      withDestinationURL: folder.appending(path: "Tools/More/Inner.app"))
    try Data("broken".utf8).write(to: folder.appending(path: "Broken.app"))
    let single = folder.appending(path: "gone.app")
    let catalog = SystemCatalog(
      places: .init(applications: [folder], single: [single], panes: folder))
    let file = folder.appending(path: "note\n.txt")
    try Data().write(to: file)
    let entries = await catalog.entries(remembered: [file.path, "/gone"])
    let titles = Set(entries.map(\.title))
    let twins = entries.filter { $0.title == "Twin" }.map(\.detail)
    #expect(Set(twins).count == 2 && !twins.contains { !$0.hasSuffix("/Twin.app") }, "\(twins)")
    #expect(titles.isSuperset(of: ["Ledger", "note .txt"]) && titles.count == 5)
    #expect(titles.isDisjoint(with: ["Hidden", "Too deep", "gone"]))
    let ledger = try #require(entries.first { $0.title == "Ledger" })
    #expect(Query("groot").score(ledger.names[1]) != nil)
  }

  @Test func reads_the_panes_of_macos_in_every_language() async throws {
    let folder = SystemCatalog.Places.mac.panes
    let english = await SystemCatalog.panes(in: folder, languages: ["en"])
    let titles = Set(english.map(\.title))
    #expect(
      titles.isSuperset(of: ["Displays", "Sound", "Keyboard", "Battery", "Network"]), "\(titles)")
    #expect(!titles.contains { $0.contains("Extension") || $0.contains("Settings") }, "\(titles)")
    let dutch = await SystemCatalog.panes(in: folder, languages: ["nl"])
    let sound = try #require(dutch.first { $0.title == "Geluid" })
    #expect(
      sound.url.absoluteString == "x-apple.systempreferences:com.apple.Sound-Settings.extension")
    #expect(sound.names.contains(Name("Sound")))
    #expect(
      Set(dutch.map(\.id)) == Set(english.map(\.id)) && dutch.count == Set(dutch.map(\.id)).count)
    let picture = await SystemSymbols().symbol(of: sound, size: 24, scale: 2)
    #expect(picture?.width == 48)
  }

  @Test func a_file_says_where_it_is() throws {
    let home = URL.homeDirectory
    #expect(SystemCatalog.file(at: home.appending(path: "a.txt"))?.detail == "Home")
    #expect(SystemCatalog.file(at: home.appending(path: "x/y/a.txt"))?.detail == "x/y")
    #expect(SystemCatalog.file(at: URL(filePath: "/tmp/a.txt"))?.detail == "/tmp")
  }

  @Test func a_question_has_no_other_meaning_for_spotlight() {
    #expect(SpotlightFinder.question("  ") == nil)
    let question = SpotlightFinder.question("a* \"b\" || c\\")
    #expect(
      question?.hasPrefix(
        #"kMDItemFSName == "*a\**"cd && kMDItemFSName == "*\"b\"*"cd && kMDItemFSName == "*||*"cd"#)
        == true, "\(question ?? "")")
    #expect(question?.contains(#""*c\\*"cd"#) == true)
  }

  @Test func knows_where_the_keys_are() throws {
    let french = try #require(KeyboardMap.named("com.apple.keylayout.French"))
    #expect(french.character(for: 0) == "q")
    let shortcut = Shortcut(keyCode: 0, character: "a", modifiers: [.command])
    #expect(shortcut.keyCode(in: french) == 12 && shortcut.label == "⌘A")
  }

  @Test func knows_the_keys_of_the_system() {
    let on: [String: Any] = [
      "kHISymbolicHotKeyCode": 49, "kHISymbolicHotKeyModifiers": 256,
      "kHISymbolicHotKeyEnabled": true,
    ]
    let off = on.merging(["kHISymbolicHotKeyEnabled": false]) { $1 }
    #expect(Keys.enabled(in: [on, off, [:]]) == [Keys(code: 49, modifiers: 256)])
    #expect(CarbonHotKeys.carbon([.command, .control, .option, .shift]) == 256 | 4096 | 2048 | 512)
  }

  @Test(.enabled(if: isWorker)) func a_shortcut_that_is_taken_is_refused() throws {
    let keys = CarbonHotKeys()
    let shortcut = Shortcut(
      keyCode: 80, character: nil, modifiers: [.command, .control, .option, .shift])
    let first = try keys.register(shortcut) {}.get()
    #expect(throws: ShortcutProblem.usedByApplication) { try keys.register(shortcut) {}.get() }
    first.release()
    try keys.register(shortcut) {}.get().release()
  }

  @Test func the_clipboard_has_what_it_says() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    #expect(SystemClipboard(pasteboard: pasteboard).write("42"))
    #expect(pasteboard.string(forType: .string) == "42")
  }
}

struct ProgramTests {
  private func run(_ arguments: [String]) throws -> (status: Int32, output: String, error: String) {
    let folder = Bundle(for: Anchor.self).bundleURL.deletingLastPathComponent()
    let process = Process()
    process.executableURL = folder.appending(path: "openthat")
    process.arguments = arguments
    let (output, error) = (Pipe(), Pipe())
    process.standardOutput = output
    process.standardError = error
    try process.run()
    process.waitUntilExit()
    func text(_ pipe: Pipe) throws -> String {
      String(decoding: try pipe.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
    }
    return (process.terminationStatus, try text(output), try text(error))
  }

  private final class Anchor {}

  @Test func prints_its_version_and_help() throws {
    let version = try run(["--version"])
    #expect(version.status == 0 && version.output.wholeMatch(of: /\d+\.\d+\.\d+\n/) != nil)
    for option in ["--help", "-h"] {
      let help = try run([option])
      #expect(help.status == 0 && help.output.hasPrefix("USAGE: openthat"))
    }
    let wrong = try run(["--wrong"])
    #expect(wrong.status == 2 && wrong.output.isEmpty && wrong.error.contains("USAGE"))
  }
}
