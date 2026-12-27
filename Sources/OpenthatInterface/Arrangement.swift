package import CoreGraphics
import Foundation
package import OpenthatCore

/// The window that has the keyboard, in a program that is not ours.
package protocol WindowInFront: AnyObject {
  /// The same for the same window, for as long as it is there.
  var key: AnyHashable { get }
  /// With y counted from the top of the first screen.
  var frame: CGRect { get }
  /// The window can take another size than the one that is asked for.
  func move(to frame: CGRect)
}

package protocol Windows: AnyObject {
  var isAllowed: Bool { get }
  func ask()
  /// Every screen without its menu bar and Dock, with y counted from the top of the first one.
  var screens: [CGRect] { get }
  /// Nothing when there is none, or when it fills its screen by itself.
  var front: (any WindowInFront)? { get }
}

/// Puts windows into their places, and back.
package final class Arrangement: Extra {
  private struct Memory {
    let key: AnyHashable
    let before: CGRect
    var after: CGRect
  }

  private static let mostRemembered = 100

  package let scheme = "window"
  package let entries: [Entry]
  private let windows: any Windows
  private var memories: [Memory] = []

  package init(windows: any Windows) {
    self.windows = windows
    entries = WindowLayout.allCases.compactMap { layout in
      URL(string: "window:\(layout.rawValue)").map {
        Entry(
          id: "window:\(layout.rawValue)", kind: .window, title: layout.title, detail: "Window",
          url: $0)
      }
    }
  }

  package func open(_ entry: Entry) async {
    let name = entry.url.absoluteString.dropFirst(scheme.count + 1)
    if let layout = WindowLayout(rawValue: String(name)) { arrange(layout) }
  }

  package func arrange(_ layout: WindowLayout) {
    guard windows.isAllowed else { return windows.ask() }
    guard let window = windows.front else { return }
    let now = window.frame
    var memory = memories.first { $0.key == window.key }
    // Moved by hand in the meantime, so the place from before is another one now.
    if let known = memory, !WindowLayout.isNear(known.after, now) { memory = nil }
    guard let next = layout.frame(of: now, on: windows.screens, before: memory?.before) else {
      return
    }
    window.move(to: next)
    memories.removeAll { $0.key == window.key }
    guard layout != .back else { return }
    memories.append(
      Memory(key: window.key, before: memory?.before ?? now, after: window.frame))
    if memories.count > Self.mostRemembered { memories.removeFirst() }
  }
}
