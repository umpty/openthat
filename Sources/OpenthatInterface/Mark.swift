package import AppKit

/// The face of the logo for the menu bar, in the colour of the menu bar.
package enum Mark {
  /// On the grid of the logo, with the empty edge cut off.
  private static let area = CGRect(x: 96, y: 116, width: 320, height: 312)

  package static let image: NSImage = {
    let size = Theme.Size.menuBarMark
    let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
      let transform = NSAffineTransform()
      transform.scale(by: size / area.width)
      transform.translateX(by: -area.minX, yBy: -area.minY)
      transform.concat()
      NSColor.black.setFill()
      NSBezierPath(ovalIn: NSRect(x: 132, y: 152, width: 88, height: 88)).fill()
      NSBezierPath(ovalIn: NSRect(x: 292, y: 152, width: 88, height: 88)).fill()
      NSBezierPath(
        roundedRect: NSRect(x: 132, y: 304, width: 172, height: 88), xRadius: 44, yRadius: 44
      ).fill()
      NSBezierPath(rect: NSRect(x: 344, y: 284, width: 36, height: 128)).fill()
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "openthat"
    return image
  }()
}
