package import AppKit

/// The window of the line. The program in front stays in front.
package final class LinePanel: NSPanel, NSWindowDelegate {
  /// How far down the screen the line stands.
  private static let drop: CGFloat = 0.24

  private let model: LineModel
  package let line: LineView
  private var top: CGFloat = 0

  package init(model: LineModel, line: LineView) {
    self.model = model
    self.line = line
    super.init(
      contentRect: line.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    level = .floating
    animationBehavior = .none
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
    hidesOnDeactivate = false
    contentView = line
    delegate = self
    title = "openthat"
    line.resized = { [weak self] in self?.fit($0) }
    line.cancelled = { [weak self] in self?.dismiss() }
  }

  package override var canBecomeKey: Bool { true }
  package override var canBecomeMain: Bool { false }

  package func toggle() { if isVisible, isKeyWindow { dismiss() } else { present() } }

  /// The place of the line on a screen with this room.
  package static func place(in area: NSRect, height: CGFloat) -> NSRect {
    let width = min(Theme.Size.line.width, area.width - 2 * Theme.Space.large)
    let top = area.maxY - (area.height * drop).rounded()
    return NSRect(
      x: (area.midX - width / 2).rounded(), y: top - height, width: width, height: height)
  }

  package func present() {
    model.clear()
    model.refreshCatalog()
    let pointer = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
    let area = Self.place(in: screen?.visibleFrame ?? .zero, height: line.height)
    top = area.maxY
    setFrame(area, display: true)
    makeKeyAndOrderFront(nil)
    makeFirstResponder(line.field)
  }

  package func dismiss() {
    guard isVisible else { return }
    orderOut(nil)
    model.clear()
  }

  /// The list grows down, and the line stays where it is.
  private func fit(_ height: CGFloat) {
    guard isVisible || top > 0 else {
      return line.setFrameSize(NSSize(width: line.frame.width, height: height))
    }
    setFrame(
      NSRect(x: frame.minX, y: top - height, width: frame.width, height: height), display: true)
    invalidateShadow()
  }

  package func windowDidResignKey(_ notification: Notification) { dismiss() }
}
