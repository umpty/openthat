import AppKit
import OpenthatInterface
import SwiftUI
import Testing

/// Views drawn without a screen, and written to the directory in `OPENTHAT_PICTURES`, if any.
enum Pictures {
  static func window(_ view: NSView, dark: Bool = false) -> NSWindow {
    if view.frame.isEmpty { view.setFrameSize(view.fittingSize) }
    let window = NSWindow(
      contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = view
    settle(window)
    return window
  }

  static func settle(_ window: NSWindow) {
    window.contentView?.layoutSubtreeIfNeeded()
    // SwiftUI follows in the next turns of the run loop.
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
  }

  @discardableResult
  static func draw(_ window: NSWindow, _ name: String) throws -> NSBitmapImageRep {
    settle(window)
    // The frame of a window with a title draws its toolbar too.
    let content = try #require(window.contentView)
    let view = window.styleMask.contains(.titled) ? content.holder ?? content : content
    let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    window.effectiveAppearance.performAsCurrentDrawingAppearance {
      view.cacheDisplay(in: view.bounds, to: picture)
    }
    if let folder = ProcessInfo.processInfo.environment["OPENTHAT_PICTURES"] {
      let data = try #require(picture.representation(using: .png, properties: [:]))
      try data.write(to: URL(filePath: folder).appending(path: "\(name).png"))
    }
    return picture
  }
}

extension NSView {
  var holder: NSView? {
    // SAFETY: the view is held by its window, and only the main thread is here.
    unsafe superview
  }

  func all<Kind: NSView>(_ kind: Kind.Type) -> [Kind] {
    subviews.flatMap { ($0 as? Kind).map { [$0] } ?? [] + $0.all(kind) }
  }
}
