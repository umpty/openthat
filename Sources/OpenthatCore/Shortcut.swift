/// A combination of keys. It follows the character it was recorded with to another keyboard layout.
package struct Shortcut: Sendable, Hashable, Codable {
  package struct Modifiers: OptionSet, Sendable, Hashable, Codable {
    package let rawValue: Int
    package init(rawValue: Int) { self.rawValue = rawValue }
    package static let control = Modifiers(rawValue: 1)
    package static let option = Modifiers(rawValue: 2)
    package static let shift = Modifiers(rawValue: 4)
    package static let command = Modifiers(rawValue: 8)
  }

  package let keyCode: UInt16
  package let character: String?
  package let modifiers: Modifiers

  package init(keyCode: UInt16, character: String?, modifiers: Modifiers) {
    self.keyCode = keyCode
    self.character = character
    self.modifiers = modifiers
  }

  /// A key that types nothing of its own is named after its position.
  package static let named: [UInt16: String] = [
    36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦",
    115: "↖", 119: "↘", 116: "⇞", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9",
    109: "F10",
    103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18",
    80: "F19", 90: "F20",
  ]

  private static let functionKeys: Set<UInt16> = [
    122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90,
  ]

  /// The keys that make sense in a combination: letters, figures, signs, space, arrows and function keys.
  package static let recordable: [UInt16] = {
    let main = (0...50).filter { ![36, 48, 51].contains($0) }.map(UInt16.init)
    return main + [123, 124, 125, 126] + functionKeys.sorted()
  }()

  /// Without a modifier the key could no longer be typed.
  package var isUsable: Bool {
    Self.functionKeys.contains(keyCode)
      || !modifiers.isDisjoint(with: [.command, .control, .option])
  }

  package var label: String {
    var label = ""
    if modifiers.contains(.control) { label += "⌃" }
    if modifiers.contains(.option) { label += "⌥" }
    if modifiers.contains(.shift) { label += "⇧" }
    if modifiers.contains(.command) { label += "⌘" }
    return label + (Self.named[keyCode] ?? character?.uppercased() ?? "Key \(keyCode)")
  }

  /// The position of the key in `layout`.
  package func keyCode(in layout: some KeyboardLayout) -> UInt16 {
    guard Self.named[keyCode] == nil, let character else { return keyCode }
    if layout.character(for: keyCode) == character { return keyCode }
    return layout.keyCode(for: character) ?? keyCode
  }
}

package protocol KeyboardLayout {
  /// What the key types while the command key is held, in lower case.
  func character(for keyCode: UInt16) -> String?
}

extension KeyboardLayout {
  private var mainKeys: ClosedRange<UInt16> { 0...50 }

  package func keyCode(for character: String) -> UInt16? {
    mainKeys.first { Shortcut.named[$0] == nil && self.character(for: $0) == character }
  }
}

package enum ShortcutProblem: Error, Sendable, Equatable {
  case usedByApplication
  case usedBySystem
  /// Another action of this application has it.
  case usedHere
  case refused
}
