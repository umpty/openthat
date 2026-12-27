package import AppKit
import OpenthatCore

/// One line of the list. It is used again for whatever stands in its place.
package final class RowView: NSView {
  private let symbol = NSImageView()
  private let title = RowView.label(Theme.Face.title)
  private let detail = RowView.label(Theme.Face.detail)
  package private(set) var row: Row?
  package private(set) var isSelected = false
  var pressed: () -> Void = {}
  var hovered: () -> Void = {}

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = Theme.Radius.row
    layer?.cornerCurve = .continuous
    symbol.imageScaling = .scaleProportionallyDown
    symbol.setAccessibilityElement(false)
    title.lineBreakMode = .byTruncatingMiddle
    detail.lineBreakMode = .byTruncatingHead
    detail.alignment = .right
    for view in [symbol, title, detail] { addSubview(view) }
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  private static func label(_ font: NSFont) -> NSTextField {
    let label = NSTextField(labelWithString: "")
    label.font = font
    label.setAccessibilityElement(false)
    return label
  }

  func show(_ row: Row, isSelected: Bool, picture: NSImage?) {
    if self.row != row {
      self.row = row
      title.stringValue = row.title
      detail.stringValue = row.detail
      setAccessibilityLabel(
        row.detail.isEmpty ? row.title : "\(row.title), \(row.detail)")
      needsLayout = true
    }
    if symbol.image !== picture { symbol.image = picture }
    self.isSelected = isSelected
    setAccessibilitySelected(isSelected)
    title.textColor = isSelected ? Theme.Colour.textOnSelected : Theme.Colour.text
    detail.textColor = isSelected ? Theme.Colour.textOnSelected : Theme.Colour.muted
    symbol.contentTintColor = title.textColor
    needsDisplay = true
  }

  package override var wantsUpdateLayer: Bool { true }

  package override func updateLayer() {
    layer?.backgroundColor = isSelected ? Theme.Colour.selected.cgColor : nil
  }

  package override func layout() {
    super.layout()
    let size = Theme.Size.symbol
    let left = Theme.Space.medium
    symbol.frame = NSRect(x: left, y: (bounds.height - size) / 2, width: size, height: size)
    let start = symbol.frame.maxX + Theme.Space.medium
    let end = bounds.width - Theme.Space.medium
    let room = end - start
    let wanted = detail.stringValue.isEmpty ? 0 : detail.width
    // The name keeps its room, and a long place gives way.
    let detailWidth = min(wanted, max(room * 0.4, room - title.width - Theme.Space.large))
    // From below, because this view is not turned around.
    let base = (bounds.height - Theme.Face.title.capHeight) / 2
    detail.place(x: end - detailWidth, width: detailWidth, base: base)
    let gap = detailWidth > 0 ? Theme.Space.large : 0
    title.place(x: start, width: room - detailWidth - gap, base: base)
  }

  package override func mouseUp(with event: NSEvent) {
    if bounds.contains(convert(event.locationInWindow, from: nil)) { pressed() }
  }

  package override func mouseMoved(with event: NSEvent) { hovered() }

  package override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
  }

  package override func accessibilityPerformPress() -> Bool {
    pressed()
    return true
  }
}
