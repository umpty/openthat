import AppKit
import Foundation

/// What the line says as its answer, at the right of the text.
func answerText() -> String {
  guard let window = line(), let area = frame(window) else { return "" }
  return all(window).filter {
    text($0, kAXRoleAttribute) == kAXStaticTextRole && !text($0, kAXValueAttribute).isEmpty
      && (frame($0).map { $0.minY - area.minY < 56 } ?? false)
  }.map { text($0, kAXValueAttribute) }.joined(separator: " ")
}

func footprint(_ process: pid_t) -> Double {
  Usage(process).map { Double($0.bytes) / 1e6 } ?? .infinity
}

func putCopy(_ text: String, mark: String? = nil, markAfter: Double = 0) {
  let pasteboard = NSPasteboard.general
  pasteboard.clearContents()
  pasteboard.setString(text, forType: .string)
  if let mark {
    wait(markAfter)
    pasteboard.setData(Data(), forType: .init(mark))
  }
}

let copies = URL.applicationSupportDirectory.appending(path: "openthat/clipboard")

func isStored(_ text: String) -> Bool {
  run("/usr/bin/grep", "-r", "-a", "-l", text, copies.path).isEmpty == false
}

/// The four repairs of the first review, in the application as it is installed.
func proveRepairs() {
  setAppearance(dark: false)
  quit()
  run("/usr/bin/defaults", "delete", identifier)
  let optionV = Data(#"{"keyCode":9,"character":"v","modifiers":2}"#.utf8)
  run(
    "/usr/bin/defaults", "write", identifier, "shortcut.clipboard", "-data",
    optionV.map { String(format: "%02x", $0) }.joined())
  run("/usr/bin/defaults", "write", identifier, "keepsClipboard", "-bool", "true")
  run("/usr/bin/defaults", "write", identifier, "expandsSnippets", "-bool", "true")
  let snippets = """
    [{"id":"00000000-0000-4000-8000-000000000001","name":"Accent","keyword":";é","text":"Accent ok"}]
    """
  let folder = URL.applicationSupportDirectory.appending(path: "openthat")
  try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try? Data(snippets.utf8).write(to: folder.appending(path: "snippets.json"))
  for name in ["Capitalization", "SpellingCorrection", "TextReplacement", "TextCompletion"] {
    run("/usr/bin/defaults", "write", "-g", "NSAutomatic\(name)Enabled", "-bool", "false")
  }
  open()
  _ = waitFor(20) { running() != nil }
  wait(3)
  guard let process = running()?.processIdentifier else { return check("it runs", false) }

  // The calculator.
  var wrong: [String] = []
  let sums = [
    ("sin(1)^2+cos(1)^2", "1"), ("ln(10)^2", "5.30189811048"), ("round(2.6)^2", "9"),
    ("sqrt(9)!", "6"), ("1e-70*1e-70", "1e-140"), ("0.1^200", "1e-200"),
    ("577-185-157", "235"), ("100/10/2", "5"), ("10-4-3", "3"), ("555-1234", ""),
    ("1-800-555-1234", ""), ("2026-12-31", ""), ("sin(30)°", "0.5"), ("1000/12", "83.3333333333"),
    ("2024-1998", "26"), ("sqrt(16) km", ""),
  ]
  for (typed, answer) in sums {
    _ = callLine()
    type(typed)
    wait(0.4)
    let shown = answerText()
    if shown != answer { wrong.append("\(typed) -> [\(shown)], not [\(answer)]") }
    key(Key.escape)
    _ = waitFor { !isLineShown() }
  }
  check("the calculator is right where it was wrong", wrong.isEmpty, "\(wrong)")

  // An accent that is typed with two keys.
  run("/usr/bin/open", "-a", "TextEdit")
  _ = waitFor(30) { front() == "TextEdit" }
  wait(1)
  key(45, .maskCommand)
  wait(2)
  type("a;")
  key(14, .maskAlternate)
  wait(0.2)
  key(14)
  check(
    "a keyword with an accent typed with two keys becomes its text",
    waitFor(5) { written() == "a" + "Accent ok" } != nil, written())

  // A mark that comes after the text.
  for number in 0..<12 {
    putCopy("late secret \(number)", mark: "org.nspasteboard.ConcealedType", markAfter: 0.03)
    wait(1.2)
  }
  putCopy("an ordinary copy")
  wait(3)
  check("what is marked a moment late is not kept", !isStored("late secret"))
  check("an ordinary copy is", isStored("an ordinary copy"))

  // What the user copied stays when openthat writes on the clipboard itself.
  func historyHas(_ text: String) -> Bool {
    key(9, .maskAlternate)
    _ = waitFor(5) { history() != nil }
    wait(0.5)
    let found = rows(history()).contains { $0.contains(text) }
    key(Key.escape)
    wait(0.3)
    return found
  }
  func pasteFromHistory(_ typed: String) {
    key(9, .maskAlternate)
    _ = waitFor(5) { history() != nil }
    wait(0.3)
    type(typed)
    wait(0.4)
    key(Key.enter)
    wait(1)
  }
  running("com.apple.TextEdit")?.activate()
  _ = waitFor { front() == "TextEdit" }
  var lost: [String] = []
  for round in 0..<4 {
    putCopy("latest QQ\(round)")
    wait(1.5)
    pasteFromHistory("latest QQ\(round)")
    wait(2)
    if !historyHas("latest QQ\(round)") { lost.append("pasted again \(round)") }
  }
  putCopy("older QQ words")
  wait(1.5)
  let image = NSImage(size: NSSize(width: 17, height: 16), flipped: false) { area in
    NSColor.blue.setFill()
    area.fill()
    return true
  }
  NSPasteboard.general.clearContents()
  NSPasteboard.general.writeObjects([image])
  wait(1.5)
  putCopy("latest QQ after the picture")
  wait(1.5)
  pasteFromHistory("picture")
  wait(2)
  if !historyHas("latest QQ after the picture") { lost.append("an older picture pasted") }
  let file = URL.documentsDirectory.appending(path: "QQfile.txt")
  try? Data("x".utf8).write(to: file)
  NSPasteboard.general.clearContents()
  NSPasteboard.general.writeObjects([file as NSURL])
  wait(1.5)
  running("com.apple.TextEdit")?.activate()
  _ = waitFor { front() == "TextEdit" }
  _ = callLine()
  type("7*6")
  wait(0.4)
  key(Key.enter)
  wait(2)
  if !historyHas("QQfile") { lost.append("a file, then an answer") }
  check("what the user copied stays when openthat writes on the clipboard", lost.isEmpty, "\(lost)")

  // A copy that is deleted right after it was pasted.
  putCopy("paste and delete")
  wait(2)
  putCopy("the one in front")
  wait(2)
  running("com.apple.TextEdit")?.activate()
  _ = waitFor { front() == "TextEdit" }
  var comeBack = 0
  for _ in 0..<5 {
    key(9, .maskAlternate)
    _ = waitFor(5) { history() != nil }
    wait(0.3)
    type("paste and")
    wait(0.3)
    key(Key.enter)
    wait(0.5)
    key(9, .maskAlternate)
    _ = waitFor(5) { history() != nil }
    wait(0.3)
    key(51, .maskCommand)
    wait(2.5)
    if isStored("paste and delete") { comeBack += 1 }
    key(Key.escape)
    putCopy("paste and delete")
    wait(2)
  }
  check(
    "a copy that was deleted after pasting does not come back", comeBack == 0, "\(comeBack) of 5")

  // A copy of 15 MB is kept, and one of 100 MB is not, and neither stays in memory.
  putCopy("small")
  wait(2)
  let start = footprint(process)
  putCopy("kept" + String(repeating: "y", count: 15_000_000))
  wait(5)
  print("     memory around a copy of 15 MB: \(start), \(footprint(process)) MB")
  check("a copy of 15 MB is kept", isStored("keptyyyyyyyyyy"))
  putCopy("small")
  wait(3)
  let before = footprint(process)
  putCopy(String(repeating: "x", count: 100_000_000))
  wait(5)
  let during = footprint(process)
  putCopy("small again")
  wait(5)
  let after = footprint(process)
  print("     memory around a copy of 100 MB: \(before), \(during), \(after) MB")
  check("a copy of 100 MB is not kept", !isStored("xxxxxxxxxxxxxxxx"))
  check(
    "a copy of 100 MB takes at most two copies of memory", during < before + 230,
    "\(before) MB, then \(during) MB")
  end("com.apple.TextEdit")
  run("/usr/bin/defaults", "write", identifier, "keepsClipboard", "-bool", "false")
  quit()
}
