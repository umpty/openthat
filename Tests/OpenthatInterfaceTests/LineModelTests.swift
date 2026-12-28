import AppKit
import Foundation
import OpenthatCore
import OpenthatInterface
import Testing

struct LineModelTests {
  @Test func programs_are_there_at_once_and_files_come_below() async {
    let desk = await Desk()
    desk.model.type("le")
    #expect(desk.titles == ["Ledger", "Lectern", "Letterbox"])
    #expect(desk.chosen == "Ledger")
    desk.model.move(by: 1)
    await desk.model.filesAreFound()
    #expect(desk.titles.suffix(2) == ["lease-2027.pdf", "lecture notes.txt"])
    #expect(desk.chosen == "Lectern")
  }

  @Test func opens_what_is_chosen_and_puts_it_first_the_next_time() async {
    let desk = await Desk()
    await desk.type("le")
    desk.model.move(by: 2)
    await desk.model.open()
    #expect(desk.mac.opened.map(\.lastPathComponent) == ["Letterbox.app"])
    #expect(desk.finishes == 1)
    desk.model.clear()
    #expect(desk.model.rows.isEmpty && desk.model.text.isEmpty)
    await desk.type("l")
    #expect(desk.titles.first == "Letterbox")
    let again = LineModel(around: desk.mac.surroundings, store: desk.store, money: desk.money)
    #expect(again.hasChoices)
  }

  @Test func a_file_that_was_opened_is_known_from_then_on() async throws {
    let desk = await Desk()
    await desk.type("lease")
    await desk.model.open()
    desk.model.refreshCatalog()
    await desk.model.catalogIsRead()
    #expect(desk.mac.remembered == ["/Users/sam/Documents/lease-2027.pdf"])
    desk.model.clear()
    desk.model.type("lease")
    #expect(desk.titles == ["lease-2027.pdf"])
    await desk.model.filesAreFound()
    #expect(desk.titles == ["lease-2027.pdf"])
    try desk.model.forgetChoices()
    await desk.model.catalogIsRead()
    #expect(!desk.model.hasChoices && desk.mac.remembered.isEmpty)
  }

  @Test func says_what_could_not_be_opened() async {
    let desk = await Desk { $0.refusesToOpen = true }
    await desk.type("ledger")
    await desk.model.open()
    #expect(desk.titles.first == "Could not open Ledger" && desk.chosen == "Ledger")
    #expect(desk.finishes == 0 && !desk.model.hasChoices)
    await desk.type("ledge")
    #expect(desk.titles.first == "Ledger")
  }

  @Test func the_answer_stands_in_the_line() async {
    let desk = await Desk()
    await desk.type("2*21")
    #expect(desk.model.answer?.text == "42" && desk.model.selection == nil)
    #expect(desk.mac.questions.isEmpty)
    await desk.model.open()
    #expect(desk.mac.clipboard == "42" && desk.finishes == 1)
    desk.mac.refusesClipboard = true
    await desk.model.open()
    #expect(desk.titles == ["Could not copy"] && desk.model.selection == nil)
    #expect(desk.finishes == 1)
  }

  @Test func an_answer_and_a_program_can_both_be_chosen() async {
    let desk = await Desk { $0.found = [made("2+2 Trainer")] }
    await desk.type("2+2")
    #expect(desk.model.answer?.text == "4" && desk.titles == ["2+2 Trainer"])
    desk.model.move(by: 1)
    #expect(desk.chosen == "2+2 Trainer")
    desk.model.move(by: -1)
    #expect(desk.model.selection == nil)
  }

  @Test func asks_for_rates_only_when_they_are_wanted() async {
    let desk = await Desk()
    await desk.type("249 usd in eur")
    #expect(desk.titles == ["Get exchange rates"] && desk.mac.fetches == 0)
    await desk.model.open()
    #expect(desk.mac.fetches == 1 && desk.model.answer?.text == "227.40 EUR")
    #expect(desk.model.answer?.day?.day == 24 && desk.finishes == 0)
    let later = Money(around: desk.mac.surroundings)
    #expect(later.rates == bankRates)
    later.refresh()
    #expect(desk.mac.fetches == 1)
  }

  @Test func renews_rates_after_a_day_and_keeps_the_old_ones_when_that_fails() async throws {
    let desk = await Desk()
    await desk.money.fetch()
    desk.mac.now += 24 * 3600
    desk.mac.rates = nil
    await desk.type("1 eur in usd")
    #expect(desk.model.answer?.text == "1.10 USD")
    while !desk.money.hasFailed { await Task.yield() }
    #expect(desk.mac.fetches == 2 && desk.model.answer?.text == "1.10 USD")
    await desk.type("2 eur in usd")
    await Task.yield()
    #expect(desk.mac.fetches == 2)
    desk.money.remove()
    #expect(desk.titles == ["Get exchange rates"])
    #expect(Money(around: desk.mac.surroundings).rates == nil)
  }

  @Test func says_when_there_are_no_rates_to_get() async {
    let desk = await Desk { $0.rates = nil }
    await desk.type("1 eur in usd")
    await desk.model.open()
    #expect(desk.titles == ["Get exchange rates", "No exchange rates from ecb.europa.eu"])
    #expect(desk.chosen == "Get exchange rates")
  }

  @Test func leaves_out_what_is_switched_off() async {
    let desk = await Desk()
    desk.store.update {
      $0.findsFiles = false
      $0.findsSettings = false
    }
    await desk.type("la")
    #expect(!desk.titles.contains("Language & Region") && desk.mac.questions.isEmpty)
  }

  @Test func only_searches_files_for_the_last_text() async {
    let desk = await Desk()
    for text in ["l", "le", "lea", "leas"] { desk.model.type(text) }
    await desk.model.filesAreFound()
    #expect(desk.mac.questions == ["leas"])
    await desk.type("l")
    #expect(desk.mac.questions == ["leas"])
  }

  @Test func a_hidden_program_is_never_found() async {
    let desk = await Desk()
    await desk.type("le")
    desk.model.hide()
    #expect(desk.titles.first == "Lectern" && !desk.titles.contains("Ledger"))
    #expect(desk.titles.contains("lease-2027.pdf"))
    #expect(desk.model.installed.map(\.title).contains("Ledger"))
    desk.model.move(by: 10)
    let before = desk.titles
    desk.model.hide()
    #expect(desk.titles == before)
    let again = PreferencesStore(storage: desk.storage)
    #expect(again.current.hidden == ["application:Ledger"])
    desk.store.update { $0.hidden = [] }
    await desk.type("led")
    #expect(desk.chosen == "Ledger")
  }

  @Test func obeys_its_own_commands() async {
    let desk = await Desk()
    await desk.type("quit openthat")
    #expect(desk.chosen == "Quit openthat")
    await desk.model.open()
    await desk.type("openthat settings")
    await desk.model.open()
    #expect(desk.commands == [.quit, .settings] && desk.mac.opened.isEmpty)
    #expect(Command(URL(filePath: "/settings")) == nil)
  }

  @Test func shows_only_real_things_in_the_finder() async {
    let desk = await Desk()
    await desk.type("ledger")
    desk.model.reveal()
    #expect(desk.mac.revealed.map(\.lastPathComponent) == ["Ledger.app"] && desk.finishes == 1)
    await desk.type("language")
    desk.model.reveal()
    #expect(desk.mac.revealed.count == 1)
  }
}
