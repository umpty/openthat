package import AppKit
package import OpenthatInterface

enum Trust {
  /// Whether macOS gave Accessibility to this program.
  ///
  /// On macOS 27 the question `AXIsProcessTrusted` alone already starts the warning of macOS, so the quiet one comes
  /// first and nobody is bothered before a function needs it.
  static var isGiven: Bool { CGPreflightPostEventAccess() && AXIsProcessTrusted() }
}

/// The windows of other programs, by accessibility.
package final class SystemWindows: Windows {
  package init() {}

  package var isAllowed: Bool { Trust.isGiven }

  package func ask() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }

  package var screens: [CGRect] {
    // The first screen has the point from which accessibility counts.
    guard let first = NSScreen.screens.first else { return [] }
    return NSScreen.screens.map { Self.fromTop($0.visibleFrame, first.frame.maxY) }
  }

  package static func fromTop(_ frame: CGRect, _ top: CGFloat) -> CGRect {
    CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
  }

  package var front: (any WindowInFront)? {
    guard let program = NSWorkspace.shared.frontmostApplication else { return nil }
    let application = Element(AXUIElementCreateApplication(program.processIdentifier))
    guard let window = application.element(kAXFocusedWindowAttribute),
      window.value("AXFullScreen") as? Bool != true
    else { return nil }
    return Window(window, of: application)
  }

  private struct Element: Hashable {
    private static let patience: Float = 0.5
    let reference: AXUIElement

    init(_ reference: AXUIElement) {
      self.reference = reference
      AXUIElementSetMessagingTimeout(reference, Self.patience)
    }

    func value(_ name: String) -> CFTypeRef? {
      var value: CFTypeRef?
      // SAFETY: the value is written by the call, which hands it over.
      return unsafe AXUIElementCopyAttributeValue(reference, name as CFString, &value) == .success
        ? value : nil
    }

    func element(_ name: String) -> Element? {
      guard let value = value(name), CFGetTypeID(value) == AXUIElementGetTypeID() else {
        return nil
      }
      // SAFETY: the type was looked at.
      return Element(unsafe unsafeDowncast(value, to: AXUIElement.self))
    }

    func set(_ name: String, _ value: CFTypeRef) {
      AXUIElementSetAttributeValue(reference, name as CFString, value)
    }

    var frame: CGRect? {
      var (point, size) = (CGPoint.zero, CGSize.zero)
      guard let first = value(kAXPositionAttribute), let second = value(kAXSizeAttribute),
        CFGetTypeID(first) == AXValueGetTypeID(), CFGetTypeID(second) == AXValueGetTypeID(),
        // SAFETY: the types were looked at, and each value is written into the type that is asked for.
        unsafe AXValueGetValue(unsafeDowncast(first, to: AXValue.self), .cgPoint, &point),
        unsafe AXValueGetValue(unsafeDowncast(second, to: AXValue.self), .cgSize, &size)
      else { return nil }
      return CGRect(origin: point, size: size)
    }
  }

  private final class Window: WindowInFront {
    /// Programs that were made for assistive technology slide their windows, and then end up elsewhere.
    private static let sliding = "AXEnhancedUserInterface"

    private let element: Element
    private let application: Element
    private(set) var frame: CGRect
    var key: AnyHashable { element }

    init?(_ element: Element, of application: Element) {
      guard let frame = element.frame else { return nil }
      self.element = element
      self.application = application
      self.frame = frame
    }

    func move(to wanted: CGRect) {
      let slides = application.value(Self.sliding) as? Bool == true
      if slides { application.set(Self.sliding, false as CFBoolean) }
      defer { if slides { application.set(Self.sliding, true as CFBoolean) } }
      // The size is limited by the screen on which the window stands, so it is set on both sides of the move.
      set(wanted.size)
      set(wanted.origin)
      set(wanted.size)
      frame = element.frame ?? wanted
    }

    private func set(_ size: CGSize) {
      var size = size
      // SAFETY: the value is copied during the call.
      if let value = unsafe AXValueCreate(.cgSize, &size) { element.set(kAXSizeAttribute, value) }
    }

    private func set(_ point: CGPoint) {
      var point = point
      // SAFETY: the value is copied during the call.
      if let value = unsafe AXValueCreate(.cgPoint, &point) {
        element.set(kAXPositionAttribute, value)
      }
    }
  }
}
