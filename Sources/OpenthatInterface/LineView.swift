package import AppKit
import OpenthatCore

/// The line, its answer and the list below it.
package final class LineView: NSView, NSTextFieldDelegate {
  package let field = NSTextField()
  private let answer = NSTextField(labelWithString: "")
  private let day = NSTextField(labelWithString: "")
  private let rule = NSBox()
  package let rowViews = (0..<Theme.Size.mostRows).map { _ in RowView() }
  private let model: LineModel
  private let symbols: Symbols
  private let locale: () -> Locale
  /// The first row that can be seen.
  package private(set) var first = 0
  private var scrolled: CGFloat = 0
  /// How much of the line an answer can take from the text.
  private static let answerShare = 0.6
  private var spoken = ""
  package var resized: (CGFloat) -> Void = { _ in }
  package var cancelled: () -> Void = {}

  package init(model: LineModel, around: Surroundings) {
    self.model = model
    locale = around.locale
    symbols = Symbols(source: around.symbols)
    super.init(frame: NSRect(origin: .zero, size: Theme.Size.line))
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
    field.setAccessibilityLabel("Search")
    answer.font = Theme.Face.answer
    answer.alignment = .right
    answer.lineBreakMode = .byTruncatingTail
    day.font = Theme.Face.detail
    day.textColor = Theme.Colour.muted
    rule.boxType = .separator
    for view in [field, answer, day, rule] { addSubview(view) }
    for (place, view) in rowViews.enumerated() {
      addSubview(view)
      view.pressed = { [weak self] in self?.press(place) }
      view.hovered = { [weak self] in
        guard let self else { return }
        model.select(first + place)
      }
    }
    symbols.arrived = { [weak self] in self?.refresh() }
    model.changed = { [weak self] in self?.refresh() }
    refresh()
  }

  @available(*, unavailable)
  package required init?(coder: NSCoder) { nil }

  package override var isFlipped: Bool { true }
  package override var wantsUpdateLayer: Bool { true }

  package override func updateLayer() {
    layer?.backgroundColor = Theme.Colour.surface.cgColor
    layer?.borderColor = Theme.Colour.border.cgColor
  }

  private var shown: Int { min(model.rows.count, Theme.Size.mostRows) }

  package var height: CGFloat {
    let list = shown == 0 ? 0 : CGFloat(shown) * Theme.Size.row + 2 * Theme.Size.edge
    return Theme.Size.line.height + list
  }

  private func refresh() {
    if field.stringValue != model.text { field.stringValue = model.text }
    first = min(first, max(0, model.rows.count - Theme.Size.mostRows))
    if let selection = model.selection {
      first = min(max(first, selection - Theme.Size.mostRows + 1), selection)
    } else {
      first = 0
    }
    answer.stringValue = model.answer?.text ?? ""
    let isChosen = model.selection == nil
    answer.textColor = isChosen ? Theme.Colour.text : Theme.Colour.muted
    day.stringValue = model.answer?.day.flatMap(text) ?? ""
    let scale = host?.backingScaleFactor ?? 2
    for (place, view) in rowViews.enumerated() {
      view.isHidden = place >= shown
      guard place < shown else { continue }
      let row = model.rows[first + place]
      view.show(
        row, isSelected: first + place == model.selection,
        picture: symbols.picture(for: row, scale: scale))
    }
    rule.isHidden = shown == 0
    if frame.height != height { resized(height) }
    needsLayout = true
    speak()
  }

  private func text(_ day: DateComponents) -> String? {
    let calendar = Calendar(identifier: .gregorian)
    return calendar.date(from: day)?.formatted(
      Date.FormatStyle(locale: locale(), calendar: calendar).day().month())
  }

  /// The text keeps the keyboard, so the choice has to be said.
  private func speak() {
    let choice: String
    if let selection = model.selection, model.rows.indices.contains(selection) {
      let row = model.rows[selection]
      choice = "\(row.title), \(row.detail), \(selection + 1) of \(model.rows.count)"
    } else {
      choice = model.answer?.text ?? ""
    }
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

  package override func layout() {
    super.layout()
    let line = Theme.Size.line
    let left = Theme.Size.edge + Theme.Space.medium
    let right = bounds.width - left
    let room = right - left
    let base = ((line.height + Theme.Face.line.capHeight) / 2).rounded()
    var end = right
    if !answer.stringValue.isEmpty {
      let most = room * Self.answerShare
      answer.font = Theme.Face.answer
      if answer.width > most { answer.font = Theme.Face.longAnswer }
      let width = min(answer.width, most)
      answer.place(x: right - width, width: width, base: base)
      end -= width + Theme.Space.medium
    }
    if !day.stringValue.isEmpty {
      day.place(x: end - day.width, width: day.width, base: base)
      end -= day.width + Theme.Space.medium
    }
    field.place(x: left, width: end - left, base: base)
    rule.frame = NSRect(x: 0, y: line.height, width: bounds.width, height: Theme.Size.border)
    for (place, view) in rowViews.enumerated() {
      view.frame = NSRect(
        x: Theme.Size.edge,
        y: line.height + Theme.Size.edge + CGFloat(place) * Theme.Size.row,
        width: bounds.width - 2 * Theme.Size.edge, height: Theme.Size.row)
    }
  }

  private func press(_ place: Int) {
    model.select(first + place)
    Task { await model.open() }
  }

  package override func scrollWheel(with event: NSEvent) {
    scrolled += event.scrollingDeltaY
    let step = event.hasPreciseScrollingDeltas ? Theme.Size.row : 1
    let rows = Int(scrolled / step)
    guard rows != 0 else { return }
    scrolled -= CGFloat(rows) * step
    model.move(by: -rows)
  }

  package func controlTextDidChange(_ notification: Notification) {
    // Text that an input method is still composing is searched for as well.
    model.type(field.currentEditor()?.string ?? field.stringValue)
  }

  package func control(
    _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
  ) -> Bool {
    switch selector {
    case #selector(moveUp), #selector(insertBacktab): model.move(by: -1)
    case #selector(moveDown), #selector(insertTab): model.move(by: 1)
    case #selector(scrollPageUp), #selector(pageUp): model.move(by: -Theme.Size.mostRows)
    case #selector(scrollPageDown), #selector(pageDown): model.move(by: Theme.Size.mostRows)
    case #selector(insertNewline): Task { await model.open() }
    case #selector(cancelOperation): cancelled()
    default: return false
    }
    return true
  }

  package override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard modifiers == .command, event.type == .keyDown else {
      return super.performKeyEquivalent(with: event)
    }
    switch event.charactersIgnoringModifiers {
    case "\r": model.reveal()
    case "w": cancelled()
    case ",": model.commanded(.settings)
    case "c" where field.currentEditor()?.selectedRange.length == 0 && model.answer != nil:
      model.copyAnswer()
    default: return super.performKeyEquivalent(with: event)
    }
    return true
  }
}

extension NSView {
  /// The window that holds this view.
  package var host: NSWindow? {
    // SAFETY: AppKit clears the property before the window goes away, and all of this happens on the main thread.
    unsafe window
  }
}
