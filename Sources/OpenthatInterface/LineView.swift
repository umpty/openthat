package import AppKit
import OpenthatCore

/// The line, its answer and the list below it.
package final class LineView: PanelView {
  private let answer = NSTextField(labelWithString: "")
  private let day = NSTextField(labelWithString: "")
  package let rowViews = (0..<Theme.Size.mostRows).map { _ in RowView() }
  private let model: LineModel
  private let symbols: Symbols
  private let locale: () -> Locale
  /// The first row that can be seen.
  package private(set) var first = 0
  private var scrolled: CGFloat = 0
  /// How much of the line an answer can take from the text.
  private static let answerShare = 0.6

  package init(model: LineModel, around: Surroundings) {
    self.model = model
    locale = around.locale
    symbols = Symbols(source: around.symbols)
    super.init(size: Theme.Size.line, label: "Search")
    answer.font = Theme.Face.answer
    answer.alignment = .right
    answer.lineBreakMode = .byTruncatingTail
    day.font = Theme.Face.detail
    day.textColor = Theme.Colour.muted
    for view in [answer, day] { addSubview(view) }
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

  private var shown: Int { min(model.rows.count, Theme.Size.mostRows) }

  package override var height: CGFloat {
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
        row.title, row.detail, isSelected: first + place == model.selection,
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

  private func speak() {
    if let selection = model.selection, model.rows.indices.contains(selection) {
      let row = model.rows[selection]
      speak("\(row.title), \(row.detail), \(selection + 1) of \(model.rows.count)")
    } else {
      speak(model.answer?.text ?? "")
    }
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

  package override func prepare() {
    model.clear()
    model.refreshCatalog()
  }

  package override func clear() { model.clear() }
  override func typed(_ text: String) { model.type(text) }
  override func move(by count: Int) { model.move(by: count) }
  override func confirm() { Task { await model.open() } }

  override func command(_ key: String) -> Bool {
    switch key {
    case "\r": model.reveal()
    case "\u{7F}", "\u{8}": model.hide()
    case ",": model.commanded(.settings)
    case "c" where field.currentEditor()?.selectedRange.length == 0 && model.answer != nil:
      model.copyAnswer()
    default: return false
    }
    return true
  }
}
