package import AppKit
import OpenthatCore
import SwiftUI

/// The settings. They are made when they are opened and let go of when they are closed.
package final class SettingsWindow: NSObject, NSWindowDelegate {
  private static let mostAttempts = 40

  package private(set) var window: NSWindow?
  private let content: () -> GeneralView
  private let presenceChanged: (Bool) -> Void
  private let askForFront: () -> Void
  private var isComing = false

  package init(
    content: @escaping () -> GeneralView, presenceChanged: @escaping (Bool) -> Void,
    askForFront: @escaping () -> Void
  ) {
    self.content = content
    self.presenceChanged = presenceChanged
    self.askForFront = askForFront
  }

  private func make() -> NSWindow {
    let controller = NSHostingController(rootView: content())
    controller.sizingOptions = .preferredContentSize
    let window = NSWindow(contentViewController: controller)
    window.title = "openthat settings"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    return window
  }

  package func show() {
    if let window, window.isVisible, isComing { return }
    let window = window ?? make()
    self.window = window
    presenceChanged(true)
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()
    Task { await comeToFront(window) }
  }

  /// macOS turns the request of a program without a place in the Dock down when it has just started. The system is asked
  /// to open the program once more then, which it does in front.
  private func comeToFront(_ window: NSWindow) async {
    guard !isComing else { return }
    isComing = true
    defer { isComing = false }
    try? await Task.sleep(for: Theme.Duration.attempt)
    if window.isVisible, !NSApp.isActive { askForFront() }
    for _ in 0..<Self.mostAttempts where window.isVisible && !NSApp.isActive {
      try? await Task.sleep(for: Theme.Duration.attempt)
    }
    if window.isVisible { window.makeKey() }
  }

  package func windowWillClose(_ notification: Notification) {
    window?.contentViewController = nil
    window = nil
    presenceChanged(false)
  }
}
