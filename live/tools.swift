import AppKit
import Foundation

let identifier = "io.github.umpty.openthat"
let out = URL(filePath: CommandLine.arguments[1])
var failures = 0

func check(_ name: String, _ isRight: Bool, _ detail: @autoclosure () -> String = "") {
  print("\(isRight ? "ok  " : "FAIL") \(name) \(detail())")
  if !isRight { failures += 1 }
}

func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

/// The milliseconds until the condition held, or nothing.
func waitFor(_ limit: Double = 10, _ condition: () -> Bool) -> Double? {
  let start = ContinuousClock.now
  while !condition() {
    if ContinuousClock.now - start > .seconds(limit) { return nil }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001))
  }
  return (ContinuousClock.now - start) / .milliseconds(1)
}

@discardableResult
func run(_ program: String, _ arguments: String...) -> String {
  let process = Process()
  process.executableURL = URL(filePath: program)
  process.arguments = arguments
  let pipe = Pipe()
  process.standardOutput = pipe
  try? process.run()
  let output = try? pipe.fileHandleForReading.readToEnd()
  process.waitUntilExit()
  return String(decoding: output ?? Data(), as: UTF8.self)
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
  var value: AnyObject?
  AXUIElementCopyAttributeValue(element, name as CFString, &value)
  return value
}

func text(_ element: AXUIElement, _ name: String) -> String {
  attribute(element, name) as? String ?? ""
}

func children(_ element: AXUIElement) -> [AXUIElement] {
  attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
}

func all(_ element: AXUIElement) -> [AXUIElement] { [element] + children(element).flatMap(all) }

func frame(_ element: AXUIElement) -> CGRect? {
  guard let value = attribute(element, "AXFrame") else { return nil }
  var area = CGRect.zero
  return AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cgRect, &area) ? area : nil
}

func running(_ identifier: String = identifier) -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: identifier).first
}

func windows() -> [AXUIElement] {
  guard let process = running()?.processIdentifier else { return [] }
  return attribute(AXUIElementCreateApplication(process), kAXWindowsAttribute) as? [AXUIElement]
    ?? []
}

/// The line itself, which unlike the settings has no buttons to close it.
func line() -> AXUIElement? {
  windows().first { text($0, kAXTitleAttribute) == "openthat" }
}

func history() -> AXUIElement? {
  windows().first { text($0, kAXTitleAttribute) == "openthat clipboard" }
}

/// What the program in front has in its text.
func written() -> String {
  guard let process = NSWorkspace.shared.frontmostApplication?.processIdentifier,
    let focus = attribute(AXUIElementCreateApplication(process), kAXFocusedUIElementAttribute)
  else { return "" }
  return text(unsafeDowncast(focus, to: AXUIElement.self), kAXValueAttribute)
}

func settings() -> AXUIElement? {
  windows().first {
    ["General", "Clipboard", "Snippets", "Windows", "Results"].contains(text($0, kAXTitleAttribute))
  }
}

/// What the rows say, and the one that is chosen.
func rows(_ window: AXUIElement? = line()) -> [String] {
  (window.map(all) ?? []).filter { text($0, kAXRoleAttribute) == kAXButtonRole }
    .map { text($0, kAXDescriptionAttribute) }
}

/// Ends a program and waits until the Finder has taken its place, which takes the keyboard from everything else.
func end(_ identifier: String) {
  running(identifier)?.forceTerminate()
  _ = waitFor { running(identifier) == nil }
  running("com.apple.finder")?.activate()
  _ = waitFor { front() == "Finder" }
  wait(1)
}

func chosen() -> String? {
  (line().map(all) ?? []).first {
    text($0, kAXRoleAttribute) == kAXButtonRole
      && attribute($0, kAXSelectedAttribute) as? Bool == true
  }.map { text($0, kAXDescriptionAttribute) }
}

/// The window that has the keyboard in the program in front.
func frontWindow() -> AXUIElement? {
  guard let process = NSWorkspace.shared.frontmostApplication?.processIdentifier,
    let window = attribute(AXUIElementCreateApplication(process), kAXFocusedWindowAttribute)
  else { return nil }
  return unsafeDowncast(window, to: AXUIElement.self)
}

/// Whether the line is on the screen, asked of the window server because that is quicker.
func isLineShown() -> Bool {
  guard let process = running()?.processIdentifier,
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
  else { return false }
  return list.contains {
    $0[kCGWindowOwnerPID as String] as? pid_t == process
      && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow))
  }
}

func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "" }

func click(_ point: CGPoint) {
  for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    wait(0.05)
  }
}

func key(_ code: Int, _ flags: CGEventFlags = []) {
  for isDown in [true, false] {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: isDown)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
    usleep(10_000)
  }
}

enum Key {
  static let space = 49
  static let enter = 36
  static let escape = 53
  static let down = 125
  static let up = 126
}

func type(_ text: String, pause: useconds_t = 10_000) {
  for character in text.utf16 {
    var unit = character
    for isDown in [true, false] {
      let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
      event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
      // Otherwise it has those of the shortcut before it.
      event?.flags = []
      event?.post(tap: .cghidEventTap)
      usleep(pause)
    }
  }
}

func picture(_ name: String, area: String? = nil) {
  wait(0.5)
  let process = Process()
  process.executableURL = URL(filePath: "/usr/sbin/screencapture")
  process.arguments =
    ["-x"] + (area.map { ["-R", $0] } ?? []) + [out.appending(path: "\(name).png").path]
  try? process.run()
  // The virtual Mac asks once whether its own agent may capture the screen.
  let start = Date()
  while process.isRunning, Date().timeIntervalSince(start) < 15 {
    allowCapture()
    wait(0.3)
  }
  if process.isRunning { process.terminate() }
}

func open() { run("/usr/bin/open", "/Applications/openthat.app") }

func quit() {
  running()?.terminate()
  check("it quits", waitFor { running() == nil } != nil)
  if let running = running() { kill(running.processIdentifier, SIGKILL) }
  wait(0.5)
}

/// Presses the shortcut and waits for an empty line.
func callLine() -> Double? {
  key(Key.space, .maskAlternate)
  let time = waitFor(5) { isLineShown() }
  wait(0.15)
  return time
}
