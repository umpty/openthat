package import AppKit
package import SwiftUI

package enum SettingsPage: String, CaseIterable, Sendable {
  case general = "General"
  case clipboard = "Clipboard"
  case snippets = "Snippets"
  case windows = "Windows"
  case results = "Results"

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .clipboard: "doc.on.clipboard"
    case .snippets: "text.quote"
    case .windows: "macwindow"
    case .results: "eye"
    }
  }
}

/// The settings. They are made when they are opened and let go of when they are closed.
package final class SettingsWindow: NSObject, NSWindowDelegate {
  private static let mostAttempts = 40

  package private(set) var window: NSWindow?
  private let content: (SettingsPage) -> AnyView
  private let presenceChanged: (Bool) -> Void
  private let askForFront: () -> Void
  private var isComing = false

  package init(
    content: @escaping (SettingsPage) -> AnyView, presenceChanged: @escaping (Bool) -> Void,
    askForFront: @escaping () -> Void
  ) {
    self.content = content
    self.presenceChanged = presenceChanged
    self.askForFront = askForFront
  }

  private func make() -> NSWindow {
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    for page in SettingsPage.allCases {
      let controller = NSHostingController(rootView: content(page))
      controller.sizingOptions = .preferredContentSize
      controller.title = page.rawValue
      let item = NSTabViewItem(viewController: controller)
      item.label = page.rawValue
      item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: nil)
      tabs.addTabViewItem(item)
    }
    let window = NSWindow(contentViewController: tabs)
    window.styleMask = [.titled, .closable]
    window.toolbarStyle = .preference
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    return window
  }

  package func show(_ page: SettingsPage?) {
    if page == nil, let window, window.isVisible, isComing { return }
    let window = window ?? make()
    self.window = window
    if let page, let tabs = window.contentViewController as? NSTabViewController {
      tabs.selectedTabViewItemIndex = SettingsPage.allCases.firstIndex(of: page) ?? 0
    }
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
