package import AppKit
import Carbon.HIToolbox
import Foundation
package import OpenthatCore

/// The keyboard layout in use, or the Latin one next to it when that types no Latin letters.
package struct KeyboardMap: KeyboardLayout {
  private let layouts: [Data]

  @MainActor package static var current: KeyboardMap {
    // SAFETY: both calls hand over a reference, which is taken here.
    let used = unsafe TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    let latin = unsafe TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
    return KeyboardMap(layouts: [used, latin].compactMap(\.self).compactMap(layoutData))
  }

  /// The layout with this identifier, such as `com.apple.keylayout.French`, whether or not it is switched on.
  @MainActor package static func named(_ identifier: String) -> KeyboardMap? {
    let filter = [kTISPropertyInputSourceID as String: identifier] as CFDictionary
    // SAFETY: the call hands over a reference to the list, which is taken here.
    guard
      let list = unsafe TISCreateInputSourceList(filter, true)?.takeRetainedValue()
        as? [TISInputSource],
      let data = list.first.flatMap(layoutData)
    else { return nil }
    return KeyboardMap(layouts: [data])
  }

  private static func layoutData(_ source: TISInputSource) -> Data? {
    // SAFETY: the property is a CFData owned by the source, which outlives the copy made here.
    guard let pointer = unsafe TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
    else { return nil }
    return unsafe Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
  }

  package func character(for keyCode: UInt16) -> String? {
    for layout in layouts {
      if let character = Self.translate(keyCode, with: layout), character.allSatisfy(\.isASCII) {
        return character
      }
    }
    return layouts.first.flatMap { Self.translate(keyCode, with: $0) }
  }

  /// What a key makes of the text, when the layout has accents that are typed with two keys.
  package enum Composed: Equatable {
    case text(String)
    /// An accent that waits for the next key.
    case waiting
    case unknown
  }

  package func compose(_ keyCode: UInt16, flags: NSEvent.ModifierFlags, state: inout UInt32)
    -> Composed
  {
    guard let layout = layouts.first else { return .unknown }
    var modifiers: UInt32 = 0
    if flags.contains(.shift) { modifiers |= UInt32(shiftKey >> 8) }
    if flags.contains(.option) { modifiers |= UInt32(optionKey >> 8) }
    if flags.contains(.capsLock) { modifiers |= UInt32(alphaLock >> 8) }
    // SAFETY: the pointer to the layout and the buffers are only used during the call, with their real lengths.
    return unsafe layout.withUnsafeBytes { bytes in
      guard let table = unsafe bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
        return .unknown
      }
      var length = 0
      var characters = [UniChar](repeating: 0, count: 8)
      let status = unsafe UCKeyTranslate(
        table, keyCode, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()), 0, &state,
        characters.count, &length, &characters)
      guard status == noErr else {
        state = 0
        return .unknown
      }
      if length == 0 { return state == 0 ? .unknown : .waiting }
      return .text(String(decoding: characters.prefix(length), as: UTF16.self))
    }
  }

  private static func translate(_ keyCode: UInt16, with layout: Data) -> String? {
    // SAFETY: the pointer to the layout and the buffers are only used during the call, with their real lengths.
    unsafe layout.withUnsafeBytes { bytes in
      guard let table = unsafe bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
        return nil
      }
      var deadKeys: UInt32 = 0
      var length = 0
      var characters = [UniChar](repeating: 0, count: 4)
      let status = unsafe UCKeyTranslate(
        table, keyCode, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
        OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters
      )
      guard status == noErr, length > 0 else { return nil }
      let text = String(decoding: characters.prefix(length), as: UTF16.self).lowercased()
      let isPrintable = text.unicodeScalars.allSatisfy { $0.properties.generalCategory != .control }
      return isPrintable && !text.trimmingCharacters(in: .whitespaces).isEmpty ? text : nil
    }
  }
}
