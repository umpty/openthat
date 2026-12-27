import CoreGraphics
import OpenthatCore
import OpenthatInterface
import Testing

struct ArrangementTests {
  private let start = CGRect(x: 100, y: 100, width: 800, height: 600)

  @Test func goes_back_to_where_the_window_was_before_everything() {
    let windows = FakeWindows()
    let window = FakeWindows.Window("a", start)
    windows.front = window
    let arrangement = Arrangement(windows: windows)
    arrangement.arrange(.back)
    #expect(window.frame == start)
    for layout in [WindowLayout.leftHalf, .whole, .topRight] { arrangement.arrange(layout) }
    #expect(window.frame == CGRect(x: 720, y: 25, width: 720, height: 438))
    arrangement.arrange(.back)
    #expect(window.frame == start)
  }

  @Test func a_window_that_was_moved_by_hand_goes_back_to_there() {
    let windows = FakeWindows()
    let window = FakeWindows.Window("a", start)
    windows.front = window
    let arrangement = Arrangement(windows: windows)
    arrangement.arrange(.leftHalf)
    window.frame = CGRect(x: 300, y: 300, width: 500, height: 500)
    arrangement.arrange(.rightHalf)
    arrangement.arrange(.back)
    #expect(window.frame == CGRect(x: 300, y: 300, width: 500, height: 500))
  }

  @Test func each_window_has_its_own_place_also_when_it_takes_another_size() {
    let windows = FakeWindows()
    let (first, second) = (
      FakeWindows.Window("a", start),
      FakeWindows.Window("b", CGRect(x: 0, y: 30, width: 300, height: 300))
    )
    first.least = CGSize(width: 900, height: 0)
    let arrangement = Arrangement(windows: windows)
    for window in [first, second] {
      windows.front = window
      arrangement.arrange(.leftThird)
    }
    #expect(first.frame.width == 900 && second.frame.width == 480)
    first.least = .zero
    windows.front = first
    arrangement.arrange(.back)
    #expect(first.frame == start && second.frame.width == 480)
  }

  @Test func asks_for_the_permission_only_when_it_is_needed() async {
    let desk = await Desk()
    let windows = desk.mac.windows
    let window = FakeWindows.Window("a", start)
    windows.front = window
    windows.isAllowed = false
    desk.model.extras = [Arrangement(windows: windows)]
    await desk.type("left half")
    #expect(desk.chosen == "Left half" && windows.asks == 0)
    await desk.model.open()
    #expect(windows.asks == 1 && window.frame == start && desk.finishes == 1)
    windows.isAllowed = true
    await desk.type("whole")
    await desk.model.open()
    #expect(window.frame == windows.screens[0])
    windows.front = nil
    await desk.type("left half")
    await desk.model.open()
    #expect(windows.asks == 1)
  }

  @Test func every_layout_has_a_name_and_a_common_shortcut_of_its_own() {
    #expect(Set(WindowLayout.allCases.map(\.title)).count == WindowLayout.allCases.count)
    let common = WindowLayout.allCases.compactMap(\.common)
    #expect(Set(common).count == WindowLayout.allCases.count)
    #expect(!common.contains { !$0.isUsable })
  }
}
