package import CoreGraphics

/// Where a window can go on its screen.
package enum WindowLayout: String, CaseIterable, Sendable {
  case leftHalf, rightHalf, topHalf, bottomHalf
  case topLeft, topRight, bottomLeft, bottomRight
  case leftThird, middleThird, rightThird, leftTwoThirds, rightTwoThirds
  case whole, middle, nextScreen, back

  package var title: String {
    switch self {
    case .leftHalf: "Left half"
    case .rightHalf: "Right half"
    case .topHalf: "Top half"
    case .bottomHalf: "Bottom half"
    case .topLeft: "Top left quarter"
    case .topRight: "Top right quarter"
    case .bottomLeft: "Bottom left quarter"
    case .bottomRight: "Bottom right quarter"
    case .leftThird: "Left third"
    case .middleThird: "Middle third"
    case .rightThird: "Right third"
    case .leftTwoThirds: "Left two thirds"
    case .rightTwoThirds: "Right two thirds"
    case .whole: "Whole screen"
    case .middle: "Middle of the screen"
    case .nextScreen: "Next screen"
    case .back: "Back where it was"
    }
  }

  /// Keys that many programs for windows share: control, option and one more.
  package var common: Shortcut? {
    let keys: [WindowLayout: (UInt16, String?)] = [
      .leftHalf: (123, nil), .rightHalf: (124, nil), .topHalf: (126, nil), .bottomHalf: (125, nil),
      .topLeft: (32, "u"), .topRight: (34, "i"), .bottomLeft: (38, "j"), .bottomRight: (40, "k"),
      .leftThird: (2, "d"), .middleThird: (3, "f"), .rightThird: (5, "g"),
      .leftTwoThirds: (14, "e"), .rightTwoThirds: (17, "t"), .whole: (36, nil), .middle: (8, "c"),
      .nextScreen: (45, "n"), .back: (51, nil),
    ]
    return keys[self].map { Shortcut(keyCode: $0, character: $1, modifiers: [.control, .option]) }
  }

  /// The part of the screen, from its top left corner, in sixths of its width and halves of its height.
  private var part: (x: Int, y: Int, width: Int, height: Int)? {
    switch self {
    case .leftHalf: (0, 0, 3, 2)
    case .rightHalf: (3, 0, 3, 2)
    case .topHalf: (0, 0, 6, 1)
    case .bottomHalf: (0, 1, 6, 1)
    case .topLeft: (0, 0, 3, 1)
    case .topRight: (3, 0, 3, 1)
    case .bottomLeft: (0, 1, 3, 1)
    case .bottomRight: (3, 1, 3, 1)
    case .leftThird: (0, 0, 2, 2)
    case .middleThird: (2, 0, 2, 2)
    case .rightThird: (4, 0, 2, 2)
    case .leftTwoThirds: (0, 0, 4, 2)
    case .rightTwoThirds: (2, 0, 4, 2)
    case .whole: (0, 0, 6, 2)
    case .middle, .nextScreen, .back: nil
    }
  }

  /// The new place of a window, with every y counted from the top as accessibility does.
  ///
  /// `screens` are the parts of the screens without the menu bar and the Dock. Two halves meet without a gap or an
  /// overlap on every width, because each edge is rounded by itself.
  package func frame(of window: CGRect, on screens: [CGRect], before: CGRect?) -> CGRect? {
    guard let index = Self.screen(of: window, in: screens) else { return nil }
    let screen = screens[index]
    if let part {
      let left = screen.minX + (screen.width * CGFloat(part.x) / 6).rounded()
      let right = screen.minX + (screen.width * CGFloat(part.x + part.width) / 6).rounded()
      let top = screen.minY + (screen.height * CGFloat(part.y) / 2).rounded()
      let bottom = screen.minY + (screen.height * CGFloat(part.y + part.height) / 2).rounded()
      return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
    switch self {
    case .middle: return Self.middle(window.size, on: screen)
    case .nextScreen:
      guard screens.count > 1 else { return nil }
      return Self.move(window, from: screen, to: screens[(index + 1) % screens.count])
    default: return before
    }
  }

  private static func middle(_ size: CGSize, on screen: CGRect) -> CGRect {
    let width = min(size.width, screen.width)
    let height = min(size.height, screen.height)
    return CGRect(
      x: (screen.midX - width / 2).rounded(), y: (screen.midY - height / 2).rounded(), width: width,
      height: height)
  }

  /// Takes the same part of the other screen when the window filled a part of this one, and keeps its size otherwise.
  private static func move(_ window: CGRect, from old: CGRect, to new: CGRect) -> CGRect {
    for layout in allCases where layout.part != nil {
      if let frame = layout.frame(of: window, on: [old], before: nil), isNear(frame, window) {
        return layout.frame(of: new, on: [new], before: nil) ?? new
      }
    }
    let width = min(window.width, new.width)
    let height = min(window.height, new.height)
    func place(
      _ start: CGFloat, _ size: CGFloat, _ from: ClosedRange<CGFloat>, _ to: ClosedRange<CGFloat>
    )
      -> CGFloat
    {
      let free = from.upperBound - from.lowerBound - size
      let share = free > 0 ? min(max((start - from.lowerBound) / free, 0), 1) : 0
      return (to.lowerBound + share * max(0, to.upperBound - to.lowerBound - size)).rounded()
    }
    return CGRect(
      x: place(window.minX, width, old.minX...old.maxX, new.minX...new.maxX),
      y: place(window.minY, height, old.minY...old.maxY, new.minY...new.maxY), width: width,
      height: height)
  }

  /// Some windows only take sizes of their own, such as whole lines of a terminal.
  package static func isNear(_ first: CGRect, _ second: CGRect) -> Bool {
    let most: CGFloat = 24
    return abs(first.minX - second.minX) < most && abs(first.minY - second.minY) < most
      && abs(first.width - second.width) < most && abs(first.height - second.height) < most
  }

  /// The screen that has most of the window, or the nearest one.
  package static func screen(of window: CGRect, in screens: [CGRect]) -> Int? {
    func shared(_ screen: CGRect) -> CGFloat {
      let common = screen.intersection(window)
      return common.isNull ? 0 : common.width * common.height
    }
    func distance(_ screen: CGRect) -> CGFloat {
      hypot(screen.midX - window.midX, screen.midY - window.midY)
    }
    return screens.indices.max {
      let (first, second) = (shared(screens[$0]), shared(screens[$1]))
      return first == second ? distance(screens[$0]) > distance(screens[$1]) : first < second
    }
  }
}
