import AppKit
import Foundation

/// What is in the text field of the line.
func typedText() -> String? {
  line().flatMap { all($0).first { text($0, kAXRoleAttribute) == kAXTextFieldRole } }
    .map { text($0, kAXValueAttribute) }
}

func lineHeight() -> Double {
  guard let process = running()?.processIdentifier,
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
  else { return 0 }
  let window = list.first {
    $0[kCGWindowOwnerPID as String] as? pid_t == process
      && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow))
  }
  return (window?[kCGWindowBounds as String] as? [String: Any])?["Height"] as? Double ?? 0
}

func luminance(_ colour: NSColor) -> Double {
  guard let colour = colour.usingColorSpace(.sRGB) else { return 0 }
  func linear(_ value: CGFloat) -> Double {
    let value = Double(value)
    return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
  }
  return 0.2126 * linear(colour.redComponent) + 0.7152 * linear(colour.greenComponent)
    + 0.0722 * linear(colour.blueComponent)
}

/// The surface of a window, and the colour in it that is furthest from the surface, which is its text.
func look(of window: AXUIElement, named name: String) -> (surface: Double, text: Double)? {
  guard let area = frame(window) else { return nil }
  let file = out.appending(path: "\(name).png")
  picture(
    name, area: "\(Int(area.minX)),\(Int(area.minY)),\(Int(area.width)),\(Int(area.height))")
  guard let data = try? Data(contentsOf: file), let image = NSBitmapImageRep(data: data) else {
    return nil
  }
  let step = max(1, image.pixelsWide / 160)
  let inset = image.pixelsWide / 20
  let surface = luminance(image.colorAt(x: inset, y: inset) ?? .clear)
  var far = surface
  for y in stride(from: inset, to: image.pixelsHigh - inset, by: step) {
    for x in stride(from: inset, to: image.pixelsWide - inset, by: step) {
      let value = luminance(image.colorAt(x: x, y: y) ?? .clear)
      if abs(value - surface) > abs(far - surface) { far = value }
    }
  }
  return (surface, far)
}

func contrast(_ first: Double, _ second: Double) -> Double {
  (max(first, second) + 0.05) / (min(first, second) + 0.05)
}

func setAppearance(dark: Bool) {
  run(
    "/usr/bin/osascript", "-e",
    "tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark)")
  wait(2)
}

func focused() -> AXUIElement? {
  guard let process = running()?.processIdentifier,
    let element = attribute(AXUIElementCreateApplication(process), kAXFocusedUIElementAttribute)
  else { return nil }
  return unsafeDowncast(element, to: AXUIElement.self)
}

func words(_ element: AXUIElement) -> [String] {
  [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXLabelValueAttribute]
    .map { text(element, $0) }
}

func attributes(_ element: AXUIElement) -> String {
  var names: CFArray?
  AXUIElementCopyAttributeNames(element, &names)
  return (names as? [String] ?? []).joined(separator: ",")
}

/// The control that stands in the row of a label.
func control(beside label: String) -> AXUIElement? {
  let elements = settings().map(all) ?? []
  guard
    let name = elements.first(where: {
      text($0, kAXRoleAttribute) == kAXStaticTextRole && text($0, kAXValueAttribute) == label
    }), let place = frame(name)
  else { return nil }
  return elements.filter {
    [kAXCheckBoxRole, kAXButtonRole, kAXPopUpButtonRole].contains(text($0, kAXRoleAttribute))
      && (frame($0).map { abs($0.midY - place.midY) < 6 && $0.minX > place.maxX } ?? false)
  }.first
}

func loginSwitch() -> AXUIElement? { control(beside: "Open at login") }

/// Presses Allow when a program of the virtual Mac asks to capture the screen.
/// Whether a question of macOS has this program in it. The virtual Mac asks its own questions.
func isAskingAboutUs() -> Bool {
  let askers = ["UserNotificationCenter", "CoreServicesUIAgent", "universalAccessAuthWarn"]
  let names = [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute]
  for process in NSWorkspace.shared.runningApplications
  where askers.contains(process.localizedName ?? "") {
    for element in all(AXUIElementCreateApplication(process.processIdentifier))
    where names.contains(where: { text(element, $0).contains("openthat") }) {
      return true
    }
  }
  return false
}

func allowCapture() {
  let askers = ["UserNotificationCenter", "CoreServicesUIAgent", "universalAccessAuthWarn"]
  for process in NSWorkspace.shared.runningApplications
  where askers.contains(process.localizedName ?? "") {
    for element in all(AXUIElementCreateApplication(process.processIdentifier)) {
      guard text(element, kAXRoleAttribute) == kAXButtonRole,
        text(element, kAXTitleAttribute) == "Allow"
      else { continue }
      AXUIElementPerformAction(element, kAXPressAction as CFString)
    }
  }
}

func isOn(_ element: AXUIElement?) -> Bool? {
  (element.flatMap { attribute($0, kAXValueAttribute) } as? NSNumber)?.boolValue
}

/// What is shown at once, what is typed at once, how fast, and in both looks, on the smallest screen.
func prove() {
  let screens = NSScreen.screens.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" }
  print("     screens:", screens)
  let visible = NSScreen.main?.visibleFrame ?? .zero
  // The accessibility interface counts from the top.
  let top = (NSScreen.screens.first?.frame.height ?? 0) - visible.maxY
  let room = CGRect(x: visible.minX, y: top, width: visible.width, height: visible.height)
  setAppearance(dark: false)
  run("/usr/bin/defaults", "delete", identifier)
  open()
  _ = waitFor(20) { settings() != nil }
  wait(1)

  // Every page of the settings fits the smallest screen, and the keyboard alone reaches the switch of the login.
  run("/usr/bin/defaults", "write", "-g", "AppleKeyboardUIMode", "-int", "2")
  var small = true
  func focusedWords() -> String {
    focused().map { "\(text($0, kAXRoleAttribute)) \(words($0).joined(separator: "/"))" } ?? ""
  }
  var pages: [String] = []
  for name in ["Clipboard", "Snippets", "Windows", "Results", "General"] {
    var reachedPage = false
    // Forward, and when the focus went into the page instead, backward.
    for direction in [CGEventFlags(), .maskShift] where !reachedPage {
      for _ in 0..<12 {
        key(48, direction)
        wait(0.15)
        if focusedWords().contains(name) {
          reachedPage = true
          break
        }
      }
    }
    key(Key.space)
    wait(0.8)
    if let window = settings(), let area = frame(window) {
      pages.append("\(text(window, kAXTitleAttribute)) \(Int(area.width))x\(Int(area.height))")
      if !room.insetBy(dx: -1, dy: -1).contains(area) || !reachedPage { small = false }
    } else {
      small = false
    }
  }
  check(
    "the keyboard alone reaches every page, and each fits the screen", small, "\(pages) in \(room)")
  check(
    "every page is another one", Set(pages.map { $0.split(separator: " ")[0] }).count == 5,
    "\(pages)")
  picture("settings-general")

  var reached: [String] = []
  var found = false
  for _ in 0..<30 {
    key(48)
    wait(0.15)
    reached.append(focusedWords())
    if let element = focused(), let place = loginSwitch(),
      let first = frame(element), let second = frame(place), first == second
    {
      found = true
      break
    }
  }
  check("the keyboard alone reaches the switch of the login", found, "\(reached)")
  let before = isOn(loginSwitch())
  key(Key.space)
  wait(2)
  let after = isOn(loginSwitch())
  check(
    "the space bar switches the login on", before == false && after == true,
    "\(String(describing: before)), then \(String(describing: after))")
  let items = run("/usr/bin/sudo", "-n", "/usr/bin/sfltool", "dumpbtm")
  check("macOS lists it as a login item", items.contains("io.github.umpty.openthat"), "")
  picture("settings-login-on")
  let process = running()?.processIdentifier ?? 0
  let whileOpen = Usage(process).map { Double($0.bytes) / 1e6 } ?? .infinity
  if let window = settings(), let button = attribute(window, kAXCloseButtonAttribute) {
    AXUIElementPerformAction(
      unsafeDowncast(button, to: AXUIElement.self), kAXPressAction as CFString)
  }
  _ = waitFor { settings() == nil }
  wait(10)
  let closed = Usage(process).map { Double($0.bytes) / 1e6 } ?? .infinity
  check(
    "memory is under 60 MB once every page of the settings was opened and closed", closed < 60,
    "\(whileOpen) MB with them open, \(closed) MB after")
  quit()
  open()
  _ = waitFor(20) { running() != nil }
  wait(2)
  _ = callLine()
  key(43, .maskCommand)
  _ = waitFor(10) { settings() != nil }
  wait(1)
  check(
    "after a new start it still opens at login", isOn(loginSwitch()) == true,
    "\(String(describing: isOn(loginSwitch())))")
  loginSwitch().map { _ = AXUIElementPerformAction($0, kAXPressAction as CFString) }
  wait(2)
  check("and it is switched off again", isOn(loginSwitch()) == false)
  if let window = settings(), let button = attribute(window, kAXCloseButtonAttribute) {
    AXUIElementPerformAction(
      unsafeDowncast(button, to: AXUIElement.self), kAXPressAction as CFString)
  }
  run("/usr/bin/defaults", "delete", "-g", "AppleKeyboardUIMode")

  // The line comes over another program, and everything that is typed at once arrives.
  run("/usr/bin/open", "-a", "TextEdit")
  _ = waitFor(30) { front() == "TextEdit" }
  wait(1)
  key(45, .maskCommand)
  wait(2)
  var lost: [String] = []
  var leaked: [String] = []
  for (round, pause) in [useconds_t](
    arrayLiteral: 2_000, 5_000, 10_000, 16_000, 2_000, 5_000, 10_000, 16_000, 3_000, 8_000
  ).enumerated() {
    key(Key.space, .maskAlternate)
    let word = [
      "calculate", "tex", "safari", "zebra", "displays", "12+30", "lease2027", "qwerty", "mn",
      "photos",
    ][round]
    type(word, pause: pause)
    _ = waitFor(2) { typedText() == word }
    let seen = typedText() ?? "nothing"
    if seen != word { lost.append("\(word) -> \(seen) at \(pause) us") }
    let behind = written()
    if !behind.isEmpty { leaked.append("\(word): \(behind)") }
    key(Key.escape)
    _ = waitFor { !isLineShown() }
    wait(0.3)
  }
  check("no letter is lost when typing starts with the key", lost.isEmpty, "\(lost)")
  check("no letter goes to the program behind", leaked.isEmpty, "\(leaked)")
  check("the program behind stays in front", front() == "TextEdit", front())

  // From the first letter to the list, seen from outside by the height of the window. A busy machine can hold up any
  // one try, so each letter counts with its quickest of three.
  var times: [Double] = []
  var misses: [String] = []
  for letter in "stmncpfadwstmncpfadw".map(String.init) {
    var tries: [Double] = []
    for _ in 0..<3 {
      _ = callLine()
      let before = ContinuousClock.now
      type(letter, pause: 0)
      if waitFor(2, { lineHeight() > 60 }) != nil {
        tries.append((ContinuousClock.now - before) / .milliseconds(1))
      }
      key(Key.escape)
      _ = waitFor { !isLineShown() }
    }
    if let quickest = tries.min() { times.append(quickest) } else { misses.append(letter) }
  }
  _ = callLine()
  type("s")
  check("the list for s has rows", waitFor(2) { rows().count > 0 } != nil)
  key(Key.escape)
  _ = waitFor { !isLineShown() }
  let ordered = times.sorted()
  check(
    "a list is there within 50 ms of a key, 19 letters of 20 (quickest of three)",
    misses.isEmpty && ordered.count == 20 && ordered[18] < 50,
    "\(times.map { Int($0) }) missing \(misses)")
  key(Key.space, .maskAlternate)
  wait(0.5)
  key(Key.escape)

  // Copying, with the keys.
  _ = callLine()
  type("7*6")
  wait(0.3)
  NSPasteboard.general.clearContents()
  key(8, .maskCommand)
  check(
    "command and C copy the answer",
    waitFor { NSPasteboard.general.string(forType: .string) == "42" } != nil,
    NSPasteboard.general.string(forType: .string) ?? "nothing")
  key(Key.escape)

  // Both looks.
  for isDark in [false, true] {
    setAppearance(dark: isDark)
    let name = isDark ? "dark" : "light"
    _ = callLine()
    type("te")
    wait(0.6)
    if let window = line(), let result = look(of: window, named: "look-\(name)") {
      check(
        "the line is \(name)", isDark ? result.surface < 0.1 : result.surface > 0.8,
        "surface \(result.surface)")
      check(
        "its text can be read in \(name)", contrast(result.surface, result.text) >= 7,
        "contrast \(contrast(result.surface, result.text))")
    } else {
      check("the line can be looked at in \(name)", false)
    }
    key(Key.escape)
    _ = waitFor { !isLineShown() }
  }
  setAppearance(dark: false)
  end("com.apple.TextEdit")
  quit()
  proveRepairs()
}
