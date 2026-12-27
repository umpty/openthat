package import AppKit

/// What fills a panel: a line to type in, and something below it.
package class PanelView: NSView, NSTextFieldDelegate {
  package let field = NSTextField()
  let rule = NSBox()
  package var resized: (CGFloat) -> Void = { _ in }
  package var cancelled: () -> Void = {}

  init(size: NSSize, label: String) {
    super.init(frame: NSRect(origin: .zero, size: size))
    wantsLayer = true
    layer?.cornerRadius = Theme.Radius.panel
    layer?.cornerCurve = .continuous
    layer?.masksToBounds = true
    layer?.borderWidth = Theme.Size.border
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = Theme.Face.line
    field.textColor = Theme.Colour.text
    field.usesSingleLineMode = true
    field.cell?.isScrollable = true
    field.cell?.wraps = false
    field.isAutomaticTextCompletionEnabled = false
    field.delegate = self
    field.setAccessibilityLabel(label)
    rule.boxType = .separator
    addSubview(field)
    addSubview(rule)
  }

  @available(*, unavailable)
  package required init?(coder: NSCoder) { nil }

  package override var isFlipped: Bool { true }
  package override var wantsUpdateLayer: Bool { true }

  package override func updateLayer() {
    layer?.backgroundColor = Theme.Colour.surface.cgColor
    layer?.borderColor = Theme.Colour.border.cgColor
  }

  /// How high it wants to be for what it shows.
  package var height: CGFloat { Theme.Size.line.height }

  /// Makes everything ready before the panel is seen, and forgets it afterwards.
  package func prepare() {}
  package func clear() {}

  func typed(_ text: String) {}
  func move(by count: Int) {}
  func confirm() {}
  /// Whether the key was used.
  func command(_ key: String) -> Bool { false }

  private var spoken = ""

  /// The text keeps the keyboard, so what is chosen has to be said.
  func speak(_ choice: String) {
    guard choice != spoken else { return }
    spoken = choice
    guard !choice.isEmpty, let host, host.isVisible else { return }
    // SAFETY: the window is alive during the call, and the values are of the types that are asked for.
    unsafe NSAccessibility.post(
      element: host, notification: .announcementRequested,
      userInfo: [
        .announcement: choice, .priority: NSAccessibilityPriorityLevel.high.rawValue,
      ])
  }

  package func controlTextDidChange(_ notification: Notification) {
    // Text that an input method is still composing is searched for as well.
    typed(field.currentEditor()?.string ?? field.stringValue)
  }

  package func control(
    _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
  ) -> Bool {
    switch selector {
    case #selector(moveUp), #selector(insertBacktab): move(by: -1)
    case #selector(moveDown), #selector(insertTab): move(by: 1)
    case #selector(scrollPageUp), #selector(pageUp): move(by: -Theme.Size.mostRows)
    case #selector(scrollPageDown), #selector(pageDown): move(by: Theme.Size.mostRows)
    case #selector(insertNewline): confirm()
    case #selector(cancelOperation): cancelled()
    default: return false
    }
    return true
  }

  package override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard modifiers == .command, event.type == .keyDown,
      let key = event.charactersIgnoringModifiers
    else { return super.performKeyEquivalent(with: event) }
    if key == "w" {
      cancelled()
      return true
    }
    return command(key) || super.performKeyEquivalent(with: event)
  }
}

extension NSView {
  /// The window that holds this view.
  package var host: NSWindow? {
    // SAFETY: AppKit clears the property before the window goes away, and all of this happens on the main thread.
    unsafe window
  }
}
