package import AppKit
import ImageIO
import OpenthatCore

/// The history: the list on the left, what was copied on the right.
package final class ClipView: PanelView {
  private static let mostShown = 20_000

  private let model: ClipModel
  package let rowViews = (0..<Theme.Size.clipRows).map { _ in
    RowView(cutting: .byTruncatingTail)
  }
  private let side = NSBox()
  private let parting = NSBox()
  private let footRule = NSBox()
  private let scroll = NSScrollView()
  private let copiedText = NSTextView()
  private let picture = NSImageView()
  private let captions = [
    NSTextField(labelWithString: "Copied"), NSTextField(labelWithString: "From"),
    NSTextField(labelWithString: "Size"),
  ]
  private let values = (0..<3).map { _ in NSTextField(labelWithString: "") }
  private let empty = NSTextField(labelWithString: "")
  private let state = NSTextField(labelWithString: "")
  private let use = NSButton()
  private let remove = NSButton()
  private let allow = NSButton()
  private var first = 0
  private var scrolled: CGFloat = 0
  private var shownContents: Clip.ID?

  package init(model: ClipModel) {
    self.model = model
    super.init(size: Theme.Size.clipboard, label: "Search the clipboard history")
    field.placeholderAttributedString = NSAttributedString(
      string: "Clipboard",
      attributes: [.font: Theme.Face.line, .foregroundColor: Theme.Colour.muted])
    side.boxType = .custom
    side.borderWidth = 0
    side.fillColor = Theme.Colour.side
    parting.boxType = .separator
    footRule.boxType = .separator
    addSubview(side, positioned: .below, relativeTo: field)
    for view in [parting, footRule, scroll, picture, empty, state, use, remove, allow] {
      addSubview(view)
    }
    scroll.drawsBackground = false
    scroll.hasHorizontalScroller = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    copiedText.isEditable = false
    copiedText.drawsBackground = false
    copiedText.font = Theme.Face.title
    copiedText.textColor = Theme.Colour.text
    copiedText.textContainerInset = .zero
    // SAFETY: the text view owns its container, and only the main thread is here.
    unsafe copiedText.textContainer?.lineFragmentPadding = 0
    copiedText.isVerticallyResizable = true
    copiedText.autoresizingMask = .width
    copiedText.setAccessibilityLabel("Copied text")
    scroll.documentView = copiedText
    picture.imageScaling = .scaleProportionallyDown
    picture.setAccessibilityLabel("Copied picture")
    for (caption, value) in zip(captions, values) {
      caption.font = Theme.Face.detail
      caption.textColor = Theme.Colour.muted
      value.font = Theme.Face.detail
      value.textColor = Theme.Colour.text
      value.lineBreakMode = .byTruncatingTail
      addSubview(caption)
      addSubview(value)
    }
    empty.font = Theme.Face.title
    empty.textColor = Theme.Colour.muted
    state.font = Theme.Face.detail
    state.textColor = Theme.Colour.muted
    prepare(use, #selector(pressUse), "↩", "Return")
    prepare(remove, #selector(pressRemove), "⌘⌫", "Command Delete")
    prepare(allow, #selector(pressAllow), "", "")
    for (place, view) in rowViews.enumerated() {
      addSubview(view)
      view.pressed = { [weak self] in
        guard let self else { return }
        model.select(first + place)
      }
    }
    model.changed = { [weak self] in self?.refresh() }
    refresh()
  }

  @available(*, unavailable)
  package required init?(coder: NSCoder) { nil }

  private func prepare(_ button: NSButton, _ action: Selector, _ keys: String, _ spoken: String) {
    button.isBordered = false
    button.target = self
    button.action = action
    button.font = Theme.Face.detail
    button.contentTintColor = Theme.Colour.muted
    button.refusesFirstResponder = true
    button.identifier = NSUserInterfaceItemIdentifier(keys)
    button.setAccessibilityHelp(spoken)
  }

  private func name(_ button: NSButton, _ title: String) {
    let keys = button.identifier?.rawValue ?? ""
    button.title = keys.isEmpty ? title : "\(title) \(keys)"
    button.setAccessibilityLabel(title)
  }

  package override var height: CGFloat { Theme.Size.clipboard.height }

  package override func prepare() {
    model.history.refreshAccess()
    model.clear()
  }

  package override func clear() { model.clear() }
  override func typed(_ text: String) { model.type(text) }
  override func move(by count: Int) { model.move(by: count) }
  override func confirm() { Task { await model.use() } }

  override func command(_ key: String) -> Bool {
    switch key {
    case "\u{7F}", "\u{8}": model.remove()
    case "c" where field.currentEditor()?.selectedRange.length == 0: confirm()
    default: return false
    }
    return true
  }

  @objc private func pressUse() { confirm() }
  @objc private func pressRemove() { model.remove() }
  @objc private func pressAllow() { model.allowPasting() }

  private func refresh() {
    if field.stringValue != model.text { field.stringValue = model.text }
    let selection = model.selection ?? 0
    first = min(first, max(0, model.clips.count - rowViews.count))
    first = min(max(first, selection - rowViews.count + 1), selection)
    for (place, view) in rowViews.enumerated() {
      let index = first + place
      view.isHidden = index >= model.clips.count
      guard index < model.clips.count else { continue }
      let clip = model.clips[index]
      view.show(
        clip.title, "", isSelected: index == model.selection, picture: Self.sign(clip.kind))
    }
    showChosen()
    empty.stringValue =
      model.clips.isEmpty ? (model.text.isEmpty ? "Nothing copied yet" : "Nothing found") : ""
    name(use, model.pastes ? "Paste" : "Copy")
    name(remove, "Delete")
    name(allow, "Allow pasting")
    use.isHidden = model.clip == nil
    remove.isHidden = model.clip == nil
    allow.isHidden = model.clip == nil || model.pastes
    state.stringValue =
      model.problem
      ?? (model.history.access == .refused
        ? "macOS does not allow reading copies" : model.clip.map(Self.name) ?? "")
    needsLayout = true
    if let clip = model.clip {
      speak("\(clip.title), \(Self.name(clip)), \(selection + 1) of \(model.clips.count)")
    }
  }

  private static func name(_ clip: Clip) -> String {
    switch clip.kind {
    case .text: "Text"
    case .link: "Link"
    case .picture: "Picture"
    case .files: clip.count == 1 ? "File" : "\(clip.count) files"
    }
  }

  private static func sign(_ kind: Clip.Kind) -> NSImage? {
    let name =
      switch kind {
      case .text: "text.alignleft"
      case .link: "link"
      case .picture: "photo"
      case .files: "doc"
      }
    return Symbols.sign(name)
  }

  private func showChosen() {
    let clip = model.clip
    let copied = model.contents
    for view in captions + values { view.isHidden = clip == nil }
    if let clip {
      let time = DateFormatter()
      time.locale = model.locale
      time.dateStyle = .medium
      time.timeStyle = .short
      time.doesRelativeDateFormatting = true
      values[0].stringValue = time.string(from: clip.date)
      let source = clip.source.flatMap(model.name)
      values[1].stringValue = source ?? "Unknown"
      values[2].stringValue = size(of: clip, copied)
    }
    let isWaiting = clip != nil && copied == nil
    // What stood there stays for the moment that the next one is read.
    guard !isWaiting, shownContents != clip?.id || clip == nil else { return }
    shownContents = clip?.id
    let text = clip.flatMap { clip -> String? in
      switch clip.kind {
      case .text, .link: copied?.text
      case .files: copied?.files.map(\.path).joined(separator: "\n")
      case .picture: nil
      }
    }
    scroll.isHidden = text == nil
    copiedText.string = String((text ?? "").prefix(Self.mostShown))
    scroll.contentView.scroll(to: .zero)
    picture.image = clip?.kind == .picture ? copied?.forms[.picture].flatMap(small) : nil
    picture.isHidden = picture.image == nil
  }

  private func size(of clip: Clip, _ copied: Copied?) -> String {
    switch clip.kind {
    case .picture: return "\(clip.width ?? 0) x \(clip.height ?? 0)"
    case .files: return clip.count == 1 ? "1 file" : "\(clip.count) files"
    case .text, .link:
      let count = copied?.text?.count ?? 0
      return count == 1
        ? "1 character" : "\(count.formatted(.number.locale(model.locale))) characters"
    }
  }

  /// Only as many pixels as there is room for.
  private func small(_ data: Data) -> NSImage? {
    let room = contentArea.size
    let scale = host?.backingScaleFactor ?? 2
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: max(room.width, room.height) * scale,
      ] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    else { return nil }
    return NSImage(
      cgImage: image,
      size: NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
  }

  private var contentArea: NSRect {
    let left = Theme.Size.clipList + Theme.Space.large
    let top = Theme.Size.line.height + Theme.Space.large
    let captionHeight = 3 * Theme.Space.large + 2 * Theme.Space.tiny
    let bottom = height - Theme.Size.foot - Theme.Space.large - captionHeight - Theme.Space.large
    return NSRect(
      x: left, y: top, width: frame.width - left - Theme.Space.large, height: bottom - top)
  }

  package override func layout() {
    super.layout()
    let line = Theme.Size.line.height
    let foot = bounds.height - Theme.Size.foot
    let left = Theme.Size.edge + Theme.Space.medium
    let right = bounds.width - Theme.Space.large
    let border = Theme.Size.border
    let list = Theme.Size.clipList
    field.place(
      x: left, width: right - left,
      base: ((line + Theme.Face.line.capHeight) / 2).rounded())
    rule.frame = NSRect(x: 0, y: line, width: bounds.width, height: border)
    footRule.frame = NSRect(x: 0, y: foot, width: bounds.width, height: border)
    parting.frame = NSRect(x: list, y: line, width: border, height: foot - line)
    side.frame = NSRect(x: list, y: line, width: bounds.width - list, height: foot - line)
    for (place, view) in rowViews.enumerated() {
      view.frame = NSRect(
        x: Theme.Size.edge, y: line + Theme.Size.edge + CGFloat(place) * Theme.Size.row,
        width: list - 2 * Theme.Size.edge, height: Theme.Size.row)
    }
    let area = contentArea
    scroll.frame = area
    picture.frame = area
    empty.place(
      x: left, width: list - 2 * left, base: line + Theme.Size.row / 2 + Theme.Space.small)
    for (place, (caption, value)) in zip(captions, values).enumerated() {
      let base =
        area.maxY + 2 * Theme.Space.large + CGFloat(place) * (Theme.Space.large + Theme.Space.tiny)
      caption.place(x: area.minX, width: caption.width, base: base)
      let start = area.minX + Theme.Size.caption
      value.place(x: start, width: area.maxX - start, base: base)
    }
    let footBase = foot + ((Theme.Size.foot + Theme.Face.detail.capHeight) / 2).rounded()
    var end = right
    for button in [remove, use, allow] where !button.isHidden {
      let width = ceil(button.intrinsicContentSize.width)
      button.frame = NSRect(
        x: end - width, y: foot + border, width: width, height: Theme.Size.foot - border)
      end -= width + Theme.Space.large
    }
    state.place(x: left, width: max(0, end - left), base: footBase)
  }

  package override func scrollWheel(with event: NSEvent) {
    scrolled += event.scrollingDeltaY
    let step = event.hasPreciseScrollingDeltas ? Theme.Size.row : 1
    let rows = Int(scrolled / step)
    guard rows != 0 else { return }
    scrolled -= CGFloat(rows) * step
    model.move(by: -rows)
  }
}
