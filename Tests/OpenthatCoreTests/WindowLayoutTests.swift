import CoreGraphics
import Testing

@testable import OpenthatCore

struct LayoutTests {
  private let screen = CGRect(x: 0, y: 25, width: 1511, height: 877)
  private let other = CGRect(x: 1511, y: -200, width: 2560, height: 1415)
  private let window = CGRect(x: 100, y: 100, width: 800, height: 600)

  private func frame(_ layout: WindowLayout) throws -> CGRect {
    try #require(layout.frame(of: window, on: [screen], before: nil))
  }

  @Test func parts_fill_the_screen_without_a_gap() throws {
    for parts in [
      [WindowLayout.leftHalf, .rightHalf], [.topHalf, .bottomHalf],
      [.leftThird, .middleThird, .rightThird],
      [.leftTwoThirds, .rightThird], [.leftThird, .rightTwoThirds],
      [.topLeft, .topRight, .bottomLeft, .bottomRight], [.whole],
    ] {
      let frames = try parts.map(frame)
      #expect(frames.reduce(0) { $0 + $1.width * $1.height } == screen.width * screen.height)
      for (index, first) in frames.enumerated() {
        #expect(screen.contains(first) && first.integral == first)
        for second in frames.dropFirst(index + 1) {
          let common = first.intersection(second)
          #expect(common.isNull || common.width * common.height == 0)
        }
      }
    }
    #expect(try frame(.topLeft).minY == screen.minY && frame(.bottomRight).maxY == screen.maxY)
  }

  @Test func the_middle_keeps_the_size_and_never_leaves_the_screen() throws {
    let middle = try frame(.middle)
    #expect(middle.size == window.size && abs(middle.midX - screen.midX) <= 1)
    let huge = CGRect(x: 0, y: 0, width: 9000, height: 9000)
    #expect(WindowLayout.middle.frame(of: huge, on: [screen], before: nil) == screen)
  }

  @Test func the_next_screen_gets_the_same_part() throws {
    let screens = [screen, other]
    #expect(WindowLayout.nextScreen.frame(of: window, on: [screen], before: nil) == nil)
    let half = try frame(.rightHalf)
    let moved = try #require(WindowLayout.nextScreen.frame(of: half, on: screens, before: nil))
    #expect(moved == WindowLayout.rightHalf.frame(of: other, on: [other], before: nil))
    #expect(WindowLayout.nextScreen.frame(of: moved, on: screens, before: nil) == half)
    let loose = try #require(WindowLayout.nextScreen.frame(of: window, on: screens, before: nil))
    #expect(loose.size == window.size && other.contains(loose))
    let large = CGRect(x: 1600, y: -100, width: 2300, height: 1200)
    let small = try #require(WindowLayout.nextScreen.frame(of: large, on: screens, before: nil))
    #expect(screen.contains(small))
  }

  @Test func goes_back_only_to_a_known_place() {
    #expect(WindowLayout.back.frame(of: window, on: [screen], before: nil) == nil)
    #expect(WindowLayout.back.frame(of: screen, on: [screen], before: window) == window)
  }

  @Test func a_window_belongs_to_the_screen_with_most_of_it() {
    let screens = [screen, other]
    #expect(
      WindowLayout.screen(of: CGRect(x: 1400, y: 100, width: 800, height: 600), in: screens) == 1)
    #expect(
      WindowLayout.screen(of: CGRect(x: 900, y: 100, width: 800, height: 600), in: screens) == 0)
    #expect(
      WindowLayout.screen(of: CGRect(x: 9000, y: 100, width: 10, height: 10), in: screens) == 1)
    #expect(WindowLayout.screen(of: window, in: []) == nil)
    #expect(WindowLayout.leftHalf.frame(of: window, on: [], before: nil) == nil)
  }
}
