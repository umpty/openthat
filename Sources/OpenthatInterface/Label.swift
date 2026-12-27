import AppKit

/// Labels are placed by their writing, and not by the box around it.
extension NSTextField {
  /// What the box has more than the text, on each side.
  private static let margin: CGFloat = 2

  /// The width of the whole text.
  var width: CGFloat { ceil(attributedStringValue.size().width) }

  /// Puts the text between `x` and `x + width`, with its line of writing at `base`.
  func place(x: CGFloat, width: CGFloat, base: CGFloat) {
    let height = ceil(intrinsicContentSize.height)
    // One point more, because a text that fits exactly is cut off.
    let box = NSSize(width: max(0, width) + 2 * Self.margin + 1, height: height)
    setFrameSize(box)
    // SAFETY: the view above holds this one, and only the main thread is here.
    let isFlipped = unsafe superview?.isFlipped == true
    let y = isFlipped ? base - firstBaselineOffsetFromTop : base - lastBaselineOffsetFromBottom
    setFrameOrigin(
      NSPoint(x: x - Self.margin - (alignment == .right ? 1 : 0), y: (y * 2).rounded() / 2))
  }
}
