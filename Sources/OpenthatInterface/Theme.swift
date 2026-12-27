import AppKit
import SwiftUI

/// Every size, colour and duration of the interface.
package enum Theme {
  enum Space {
    static let tiny: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
  }

  enum Size {
    static let line = CGSize(width: 640, height: 56)
    static let clipboard = CGSize(width: 760, height: 456)
    static let clipList: CGFloat = 304
    static let clipRows = 9
    static let foot: CGFloat = 40
    static let caption: CGFloat = 80
    static let row: CGFloat = 36
    static let symbol: CGFloat = 24
    /// Around the rows.
    static let edge: CGFloat = 4
    static let mostRows = 8
    static let border: CGFloat = 1
    static let settings: CGFloat = 520
    static let wideSettings = CGSize(width: 640, height: 440)
    static let snippetList: CGFloat = 208
    static let shortcut: CGFloat = 128
    static let menuBarMark: CGFloat = 16
  }

  enum Radius {
    static let panel: CGFloat = 12
    static let row: CGFloat = 8
  }

  enum Face {
    static let line = NSFont.systemFont(ofSize: 22)
    static let answer = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .medium)
    static let longAnswer = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
    static let title = NSFont.systemFont(ofSize: 15)
    static let detail = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
  }

  enum Colour {
    static let surface = NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      return isDark
        ? NSColor(srgbRed: 0.165, green: 0.18, blue: 0.204, alpha: 1)
        : NSColor(srgbRed: 0.984, green: 0.984, blue: 0.988, alpha: 1)
    }
    static let text = NSColor.labelColor
    /// The secondary colour of the system is too faint for small text on these surfaces.
    static let muted = NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      return isDark
        ? NSColor(srgbRed: 0.663, green: 0.69, blue: 0.725, alpha: 1)
        : NSColor(srgbRed: 0.361, green: 0.388, blue: 0.424, alpha: 1)
    }
    static let side = NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      return isDark
        ? NSColor(srgbRed: 0.141, green: 0.157, blue: 0.176, alpha: 1)
        : NSColor(srgbRed: 0.949, green: 0.953, blue: 0.961, alpha: 1)
    }
    static let border = NSColor.separatorColor
    static let selected = NSColor.selectedContentBackgroundColor
    static let textOnSelected = NSColor.alternateSelectedControlTextColor
  }

  enum Duration {
    static let attempt = Swift.Duration.milliseconds(50)
  }
}
