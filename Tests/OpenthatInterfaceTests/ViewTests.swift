import AppKit
import OpenthatCore
import OpenthatInterface
import SwiftUI
import Testing

struct ViewTests {
  private func draw(_ desk: Desk, _ name: String) async throws {
    for isDark in [false, true] {
      let window = Pictures.window(desk.view, dark: isDark)
      // The pictures in front of the names come a moment later.
      for _ in 0..<50 { await Task.yield() }
      let picture = try Pictures.draw(window, "\(name)-\(isDark ? "dark" : "light")")
      #expect(picture.pixelsWide > 0)
      window.contentView = nil
    }
  }

  @Test func draws_every_state() async throws {
    let desk = await Desk { mac in
      mac.found += [
        made("Lens", .application),
        made(
          "A program with a very long name that nobody could ever read to the end of", .application),
        made("Legal Archive", .application), made("Levels"),
      ]
      mac.files += [
        made(
          "letter to the housing association about the lease.docx", .file,
          "Documents/Correspondence/Housing association/2027/Drafts that are not finished"),
        made("legend.png", .file, "Pictures"),
      ]
    }
    try await draw(desk, "empty")
    await desk.type("le")
    try await draw(desk, "list")
    desk.model.move(by: 20)
    try await draw(desk, "end")
    #expect(desk.view.first > 0)
    await desk.type("(12.5+3)*4")
    try await draw(desk, "answer")
    await desk.type("249 usd in eur")
    try await draw(desk, "rates-wanted")
    await desk.model.open()
    try await draw(desk, "money")
    await desk.type("2^90 + 123456789 * 987654321 + 123456789 * 987654321 + 123456789")
    try await draw(desk, "long-answer")
    desk.mac.refusesToOpen = true
    await desk.type("ledger")
    await desk.model.open()
    try await draw(desk, "refused")
  }

  @Test func the_line_is_as_high_as_what_it_shows() async {
    let desk = await Desk()
    #expect(desk.view.frame.height == 56)
    await desk.type("le")
    let withFiveRows: CGFloat = 56 + 5 * 36 + 8
    #expect(desk.view.frame.height == withFiveRows)
    #expect(desk.view.rowViews.filter { !$0.isHidden }.count == 5)
    await desk.type("zzzz qqqq")
    #expect(desk.view.frame.height == 56)
  }

  @Test func every_row_is_on_the_same_lines() async throws {
    let desk = await Desk()
    await desk.type("le")
    let window = Pictures.window(desk.view)
    let rows = desk.view.rowViews.filter { !$0.isHidden }
    let lefts = Set(rows.map { $0.subviews.map(\.frame.minX)[1] })
    #expect(lefts.count == 1)
    for (above, below) in zip(rows, rows.dropFirst()) {
      #expect(above.frame.maxY == below.frame.minY && above.frame.minX == below.frame.minX)
    }
    #expect(try #require(rows.last).frame.maxY + 4 == desk.view.frame.height)
    window.contentView = nil
  }

  @Test func keys_move_choose_and_close() async throws {
    let desk = await Desk()
    var isCancelled = false
    desk.view.cancelled = { isCancelled = true }
    await desk.type("le")
    #expect(desk.press(#selector(NSResponder.moveDown)) && desk.chosen == "Lectern")
    #expect(desk.press(#selector(NSResponder.moveUp)) && desk.chosen == "Ledger")
    #expect(desk.press(#selector(NSResponder.insertTab)) && desk.chosen == "Lectern")
    #expect(desk.press(#selector(NSResponder.insertBacktab)) && desk.chosen == "Ledger")
    #expect(desk.press(#selector(NSResponder.pageDown)) && desk.chosen == "lecture notes.txt")
    #expect(desk.press(#selector(NSResponder.pageUp)) && desk.chosen == "Ledger")
    #expect(!desk.press(#selector(NSResponder.moveLeft)))
    #expect(desk.press(#selector(NSResponder.insertNewline)))
    while desk.finishes == 0 { await Task.yield() }
    #expect(desk.mac.opened.count == 1)
    #expect(desk.press(#selector(NSResponder.cancelOperation)) && isCancelled)
  }

  private func key(_ characters: String) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: 0))
  }

  @Test func command_keys_do_the_other_things() async throws {
    let desk = await Desk()
    var isCancelled = false
    desk.view.cancelled = { isCancelled = true }
    await desk.type("ledger")
    #expect(desk.view.performKeyEquivalent(with: try key("\r")))
    #expect(desk.mac.revealed.count == 1)
    #expect(desk.view.performKeyEquivalent(with: try key(",")) && desk.commands == [.settings])
    #expect(desk.view.performKeyEquivalent(with: try key("w")) && isCancelled)
    #expect(!desk.view.performKeyEquivalent(with: try key("j")))
  }

  @Test func a_row_can_be_pressed_and_is_named() async throws {
    let desk = await Desk()
    await desk.type("le")
    let row = desk.view.rowViews[1]
    #expect(row.accessibilityLabel() == "Lectern, Application" && !row.isAccessibilitySelected())
    #expect(row.accessibilityPerformPress())
    while desk.finishes == 0 { await Task.yield() }
    #expect(desk.mac.opened.map(\.lastPathComponent) == ["Lectern.app"])
  }

  @Test func the_line_stays_where_it_is_on_every_screen() {
    let screen = NSRect(x: 100, y: 50, width: 1440, height: 900)
    let (low, high) = (
      LinePanel.place(in: screen, size: NSSize(width: 640, height: 56)),
      LinePanel.place(in: screen, size: NSSize(width: 640, height: 300))
    )
    #expect(low.maxY == high.maxY && low.midX == screen.midX && screen.contains(high))
    #expect(
      LinePanel.place(
        in: NSRect(x: 0, y: 0, width: 500, height: 400), size: NSSize(width: 640, height: 56)
      ).width == 468)
  }

  @Test func draws_the_settings_in_every_state() async throws {
    let mac = FakeMac()
    defer { try? FileManager.default.removeItem(at: mac.folder) }
    let application = Application(storage: MemoryStorage(), around: mac.surroundings)
    application.model.refreshCatalog()
    await application.model.catalogIsRead()
    application.model.type("1 eur in usd")
    for state in ["standard", "refused"] {
      if state == "refused" {
        mac.hotKeys.problem = .usedByApplication
        mac.state = .refused
        mac.rates = nil
        mac.access = .refused
        application.store.update {
          $0.keepsClipboard = true
          $0.shortcuts[.clipboard] = Shortcut(keyCode: 9, character: "v", modifiers: .option)
          $0.leftOut = ["com.example.letterbox", "com.example.unknown"]
        }
        application.history.refreshAccess()
        application.snippets.replace([
          Snippet(name: "Address", keyword: ";ad", text: "Harbor Street 14\n2nd floor"),
          Snippet(name: "Regards", keyword: "rgds", text: "Kind regards,\n{cursor}"),
        ])
        await application.model.open()
      }
      for isDark in [false, true] {
        for page in SettingsPage.allCases {
          let view = NSHostingView(rootView: application.settingsView(page))
          try Pictures.draw(
            Pictures.window(view, dark: isDark),
            "settings-\(page.rawValue)-\(state)-\(isDark ? "dark" : "light")")
        }
      }
    }
  }

  @Test func the_mark_has_the_colour_of_the_menu_bar() {
    #expect(Mark.image.isTemplate && Mark.image.size == NSSize(width: 16, height: 16))
    #expect(Mark.image.tiffRepresentation != nil)
  }
}
