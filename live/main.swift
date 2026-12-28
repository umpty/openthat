import AppKit
import Carbon.HIToolbox
import Foundation

// Uses the installed application the way a person does.
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else {
  print("live tests take over the screen and the keyboard, so they only run on a worker")
  exit(2)
}

// Every line at once, also when the run is ended in the middle.
setlinebuf(stdout)
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "proof" {
  prove()
  exit(failures == 0 ? 0 : 1)
}
if CommandLine.arguments.count > 2 { soak(minutes: Double(CommandLine.arguments[2]) ?? 30) }

let finder = "com.apple.finder"

// A first start.
run("/usr/bin/defaults", "delete", identifier)
open()
check("the first start shows the settings", waitFor(20) { settings() != nil } != nil)
wait(1)
picture("settings")
check(
  "the shortcut is free",
  !(settings().map(all) ?? []).contains { text($0, kAXValueAttribute).contains("sed by") })
if let settings = settings(), let button = attribute(settings, kAXCloseButtonAttribute) {
  AXUIElementPerformAction(unsafeDowncast(button, to: AXUIElement.self), kAXPressAction as CFString)
}
check("the settings close", waitFor { settings() == nil } != nil)

// The line comes over the program in front and leaves it there.
running(finder)?.activate()
_ = waitFor { front() == "Finder" }
var openings: [Double] = []
for _ in 0..<20 {
  if let time = callLine() { openings.append(time) }
  key(Key.escape)
  _ = waitFor { !isLineShown() }
}
check(
  "the line opens within 100 ms", openings.count == 20 && openings.sorted()[18] < 100,
  "\(openings.map { Int($0) })")
check("the program in front stays there", front() == "Finder", front())

_ = callLine()
picture("line")
type("te")
check(
  "programs are found", waitFor { rows().contains { $0.hasPrefix("TextEdit") } } != nil, "\(rows())"
)
picture("list")
type("xtedit")
_ = waitFor { chosen()?.hasPrefix("TextEdit") == true }
key(Key.enter)
check(
  "return opens the program in front",
  waitFor(30) { front() == "TextEdit" } != nil, front())
check("the line is gone after that", !isLineShown())
end("com.apple.TextEdit")

// Settings of macOS.
_ = callLine()
type("displays")
check(
  "settings are found", waitFor { chosen() == "Displays, System Settings" } != nil, "\(rows())")
picture("settings-of-macos")
key(Key.enter)
check(
  "a pane opens",
  waitFor(30) { running("com.apple.systempreferences") != nil } != nil)
wait(3)
picture("pane")
end("com.apple.systempreferences")

// The calculator.
_ = callLine()
type("(12.5+3)*4")
wait(0.3)
picture("calculator")
key(Key.enter)
check(
  "return copies the answer",
  waitFor { NSPasteboard.general.string(forType: .string) == "62" } != nil)
_ = callLine()
type("5 ft 11 in to cm")
wait(0.3)
picture("units")
key(Key.escape)

// Files, by the index of Spotlight.
let documents = URL.documentsDirectory
let report = documents.appending(path: "zebra crossing 2027.txt")
try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
try? Data("stripes".utf8).write(to: report)
let isIndexed =
  waitFor(120) {
    // An index that has just been switched on forgets what it was given too early.
    run("/usr/bin/mdimport", report.path)
    wait(2)
    return run("/usr/bin/mdfind", "-name", "zebra crossing").contains(report.lastPathComponent)
  } != nil
if isIndexed {
  _ = callLine()
  type("zebra cro")
  let isFound = waitFor(5) { rows().contains { $0.hasPrefix(report.lastPathComponent) } }
  check("files are found", isFound != nil, "\(rows()) \(isFound ?? 0) ms")
  picture("file")
  check(
    "no question of macOS came for that",
    run("/usr/bin/pgrep", "-x", "UserNotificationCenter").isEmpty)
  key(Key.enter)
  check("a file opens", waitFor(30) { front() == "TextEdit" } != nil, front())
  end("com.apple.TextEdit")
  _ = callLine()
  type("zeb")
  wait(0.02)
  check(
    "a file that was opened is there at once", chosen()?.hasPrefix("zebra") == true, "\(rows())")
  key(Key.escape)
} else {
  check("Spotlight has an index, so files could be tested", false)
}

// It learns.
_ = callLine()
type("s")
_ = waitFor { rows().count > 3 }
key(Key.down)
key(Key.down)
wait(0.1)
let wanted = chosen() ?? "nothing"
key(Key.enter)
wait(4)
if let program = NSWorkspace.shared.frontmostApplication?.bundleIdentifier { end(program) }
_ = callLine()
type("s")
wait(0.3)
check("what was chosen comes first", chosen() == wanted, "\(wanted), then \(chosen() ?? "nothing")")
key(Key.escape)

// Ways out.
_ = callLine()
key(Key.space, .maskAlternate)
check("the shortcut closes the line too", waitFor { !isLineShown() } != nil)
_ = callLine()
click(CGPoint(x: 200, y: 700))
check("a click elsewhere closes the line", waitFor { !isLineShown() } != nil)

// The dark look.
run(
  "/usr/bin/osascript", "-e",
  "tell application \"System Events\" to tell appearance preferences to set dark mode to true")
wait(2)
_ = callLine()
type("s")
wait(0.5)
picture("dark")
key(Key.escape)

// At rest.
wait(5)
if let process = running()?.processIdentifier {
  // In parts, so that work which only follows the last use can be told from work that goes on.
  let parts = (0..<4).compactMap { _ in measure(process, for: 30) }
  print("     each 30 s:", parts.map { "\($0.seconds) s, \($0.wakes) wakes" })
  let rest = (
    seconds: parts.reduce(0) { $0 + $1.seconds }, wakes: parts.reduce(0) { $0 + $1.wakes },
    megabytes: parts.last?.megabytes ?? .infinity
  )
  check("it was measured", parts.count == 4)
  check("it rests", rest.seconds < 0.05, "\(rest.seconds) s of processor time in 120 s")
  check("it hardly wakes", rest.wakes < 60, "\(rest.wakes) wakes in 120 s")
  check("it stays small", rest.megabytes < 60, "\(rest.megabytes) MB")
}
let connections = run(
  "/usr/sbin/lsof", "-nP", "-a", "-i", "-p", "\(running()?.processIdentifier ?? 0)")
check("it opened no connection", connections.isEmpty, connections)
let store = URL.applicationSupportDirectory.appending(path: "openthat")
let permissions = run(
  "/usr/bin/stat", "-f", "%Lp", store.path, store.appending(path: "choices.json").path)
check("only its user can read what it learned", permissions == "700\n600\n", permissions)
quit()

// The clipboard, with option and V.
let optionV = Data(#"{"keyCode":9,"character":"v","modifiers":2}"#.utf8)
run(
  "/usr/bin/defaults", "write", identifier, "shortcut.clipboard", "-data",
  optionV.map { String(format: "%02x", $0) }.joined())
run("/usr/bin/defaults", "write", identifier, "keepsClipboard", "-bool", "true")
open()
_ = waitFor(20) { running() != nil }
wait(3)
func put(_ text: String, _ mark: String? = nil) {
  let pasteboard = NSPasteboard.general
  pasteboard.clearContents()
  pasteboard.setString(text, forType: .string)
  if let mark { pasteboard.setData(Data(), forType: .init(mark)) }
  wait(2)
}
let clipboard = URL.applicationSupportDirectory.appending(path: "openthat/clipboard")
func isOnDisk(_ text: String) -> Bool {
  run("/usr/bin/grep", "-r", "-a", "-l", text, clipboard.path).isEmpty == false
}
put("first copy of the day")
picture("after-a-copy")
let asker = run(
  "/usr/bin/pgrep", "-lf", "UserNotificationCenter|CoreServicesUIAgent|universalAccessAuthWarn")
print("     macOS asks: \(asker.isEmpty ? "nothing" : asker)")
put("a password", "org.nspasteboard.ConcealedType")
put("second copy of the day")
run("/usr/bin/open", "-a", "TextEdit")
_ = waitFor(30) { front() == "TextEdit" }
wait(1)
key(45, .maskCommand)
wait(2)
key(9, .maskAlternate)
let opened = waitFor(5) { history() != nil }
wait(0.5)
picture("clipboard")
check("the history opens", opened != nil)
check(
  "copies are kept, and nothing that is marked",
  rows(history()).filter { !["Paste", "Delete"].contains($0) }
    == ["second copy of the day", "first copy of the day"]
    && !isOnDisk("a password"), "\(rows(history()))")
type("first")
wait(0.3)
key(Key.enter)
check(
  "a copy is pasted into the program in front",
  waitFor(5) { written() == "first copy of the day" } != nil, "\(front()): \(written())")
picture("pasted")
wait(2)
key(9, .maskAlternate)
_ = waitFor(5) { history() != nil }
wait(0.5)
key(51, .maskCommand)
check(
  "what is deleted is gone from the disk",
  waitFor(5) { !isOnDisk("first copy of the day") } != nil && isOnDisk("second copy of the day"))
key(Key.escape)
end("com.apple.TextEdit")
wait(25)
if let process = running()?.processIdentifier, let rest = measure(process, for: 60) {
  check(
    "it watches without work", rest.seconds < 0.1,
    "\(rest.seconds) s of processor time and \(rest.wakes) wakes in 60 s, \(rest.megabytes) MB")
}
run("/usr/bin/defaults", "write", identifier, "keepsClipboard", "-bool", "false")
quit()

// Snippets, while typing and from the line.
let snippets = """
  [{"id":"00000000-0000-4000-8000-000000000001","name":"Address","keyword":";ad","text":"Harbor Street 14"},
  {"id":"00000000-0000-4000-8000-000000000002","name":"Letter","keyword":"ltr","text":"Dear {cursor},\\nbye"}]
  """
let folder = URL.applicationSupportDirectory.appending(path: "openthat")
try? Data(snippets.utf8).write(to: folder.appending(path: "snippets.json"))
run("/usr/bin/defaults", "write", identifier, "expandsSnippets", "-bool", "true")
// TextEdit would change what is typed by itself.
for name in ["Capitalization", "SpellingCorrection", "TextReplacement", "TextCompletion"] {
  run("/usr/bin/defaults", "write", "-g", "NSAutomatic\(name)Enabled", "-bool", "false")
}
run(
  "/usr/bin/defaults", "write", "com.apple.TextEdit", "CorrectSpellingAutomatically", "-bool",
  "false")
open()
_ = waitFor(20) { running() != nil }
wait(3)
run("/usr/bin/open", "-a", "TextEdit")
_ = waitFor(30) { front() == "TextEdit" }
wait(1)
key(45, .maskCommand)
wait(2)
NSPasteboard.general.clearContents()
NSPasteboard.general.setString("what was there", forType: .string)
// Faster than anybody types: 30 keys in a second.
type("to ;ad and ", pause: 16_000)
check(
  "a keyword becomes its text",
  waitFor(5) { written() == "to Harbor Street 14 and " } != nil, written())
type("altr ltr ", pause: 16_000)
wait(2)
type("Sam")
check(
  "a longer text goes over the clipboard, with the cursor in its place",
  waitFor(5) { written() == "to Harbor Street 14 and altr Dear Sam,\nbye " } != nil, written())
check(
  "the clipboard has its contents back",
  waitFor(5) { NSPasteboard.general.string(forType: .string) == "what was there" } != nil,
  NSPasteboard.general.string(forType: .string) ?? "")
picture("snippets")
key(45, .maskCommand)
wait(2)
_ = callLine()
type("addre")
wait(0.3)
key(Key.enter)
check(
  "a snippet from the line goes into the program in front",
  waitFor(5) { written() == "Harbor Street 14" } != nil, written())

// A password field, in which nothing may be written.
let dialog = Process()
let dialogAnswer = Pipe()
dialog.executableURL = URL(filePath: "/usr/bin/osascript")
dialog.arguments = [
  "-e", "display dialog \"Password\" default answer \"\" with hidden answer",
]
dialog.standardOutput = dialogAnswer
try? dialog.run()
wait(3)
type(";ad ")
wait(1)
picture("password")
key(Key.enter)
dialog.waitUntilExit()
let typed = String(
  decoding: (try? dialogAnswer.fileHandleForReading.readToEnd()) ?? Data(), as: UTF8.self)
check("nothing is written into a password field", typed.contains("text returned:;ad"), typed)
running("com.apple.TextEdit")?.activate()
_ = waitFor { front() == "TextEdit" }
wait(1)

// Windows.
let screen = NSScreen.main?.visibleFrame ?? .zero
let start = frontWindow().flatMap(frame) ?? .zero
func arrange(_ name: String) -> CGRect {
  _ = callLine()
  type(name)
  wait(0.3)
  key(Key.enter)
  wait(1)
  return frontWindow().flatMap(frame) ?? .zero
}
let left = arrange("left half")
picture("left-half")
let right = arrange("right half")
check(
  "two halves fill the screen",
  left.minX == screen.minX && abs(left.width - screen.width / 2) <= 1 && right.minX == left.maxX
    && right.maxX == screen.maxX && abs(left.height - screen.height) <= 2,
  "\(left) \(right) \(screen)")
check("a window goes back", arrange("back where") == start, "\(start)")
end("com.apple.TextEdit")

// Something that is never found again.
_ = callLine()
type("chess")
_ = waitFor { chosen() == "Chess, Application" }
key(51, .maskCommand)
check("a program is hidden", waitFor { !rows().contains("Chess, Application") } != nil, "\(rows())")
key(Key.escape)
_ = callLine()
type("chess")
wait(0.5)
check("it stays hidden", !rows().contains("Chess, Application"), "\(rows())")
key(Key.escape)
quit()

// Another program has the shortcut.
var holder: EventHotKeyRef?
let status = RegisterEventHotKey(
  UInt32(Key.space), UInt32(optionKey), EventHotKeyID(signature: 1, id: 1),
  GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &holder)
open()
let isSaid =
  waitFor(20) {
    (settings().map(all) ?? []).contains {
      text($0, kAXValueAttribute) == "Used by another application"
        || text($0, kAXDescriptionAttribute) == "Used by another application"
    }
  } != nil
picture("taken")
check("it says that the shortcut is taken", status == noErr && isSaid)
quit()
exit(failures == 0 ? 0 : 1)
