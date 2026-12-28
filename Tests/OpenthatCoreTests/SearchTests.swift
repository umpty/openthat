import Foundation
import Testing

@testable import OpenthatCore

let now = Date(timeIntervalSince1970: 1_798_000_000)

func entry(_ title: String, _ kind: Kind = .application, _ others: [String] = []) -> Entry {
  Entry(
    id: title, kind: kind, title: title, detail: "", url: URL(filePath: "/\(title)"),
    otherNames: others)
}

private func titles(_ text: String, _ entries: [Entry], _ choices: Choices = Choices()) -> [String]
{
  Search.hits(Query(text), in: entries, choices: choices, at: now).map(\.entry.title)
}

struct SearchTests {
  @Test(arguments: [
    ("Visual Studio Code", [0, 6, 12]), ("QuickTime Player", [0, 5, 9]), ("iTerm2", [0, 1, 5]),
    ("1Password 8", [0, 1, 9]), ("VSCodium", [0, 2]), ("Wi-Fi", [0, 2]), ("St. John's", [0, 2]),
  ])
  func finds_the_words_of_a_name(_ text: String, _ starts: [Int]) {
    #expect(Name(text).starts == starts, "\(text)")
  }

  @Test func compares_without_case_accents_and_signs() {
    #expect(Name("Büro-Übersicht").letters == Name("buro ubersicht").letters)
    #expect(Name("Søk Straße").letters == Name("sok strasse").letters)
    #expect(Name("...").isEmpty)
  }

  private let programs = [
    "Safari", "System Settings", "Visual Studio Code", "Calendar", "Calculator", "Mail", "Maps",
    "Terminal", "Text Editor", "Photos", "Photo Booth", "Music",
  ].map { entry($0) }

  @Test(arguments: [
    ("saf", "Safari"), ("SAFARI", "Safari"), ("vsc", "Visual Studio Code"),
    ("vscode", "Visual Studio Code"),
    ("code", "Visual Studio Code"), ("code vis", "Visual Studio Code"),
    ("syset", "System Settings"),
    ("settings", "System Settings"), ("calc", "Calculator"), ("booth", "Photo Booth"),
    ("safrai", "Safari"), ("clendar", "Calendar"), ("calemdar", "Calendar"),
    ("termnal", "Terminal"),
    ("te", "Terminal"), ("photo", "Photos"), ("texted", "Text Editor"),
  ])
  func puts_the_meant_one_first(_ text: String, _ expected: String) {
    #expect(titles(text, programs).first == expected, "\(text): \(titles(text, programs))")
  }

  @Test func shows_nothing_that_does_not_fit() {
    #expect(titles("zzz", programs).isEmpty)
    #expect(titles("", programs).isEmpty)
    #expect(titles("  ", programs).isEmpty)
    #expect(!titles("m", programs).contains("Terminal"))
  }

  @Test func finds_other_names_and_other_scripts() {
    let entries = [
      entry("Rekenmachine", .application, ["Calculator"]), entry("日本語"), entry("Почта"),
    ]
    #expect(titles("calc", entries) == ["Rekenmachine"])
    #expect(titles("日本", entries) == ["日本語"])
    #expect(titles("poc", entries) == ["Почта"])
  }

  @Test func an_application_comes_before_a_file() {
    #expect(
      titles("rep", [entry("report.pdf", .file), entry("Reports")]) == ["Reports", "report.pdf"])
  }

  @Test func learns_what_is_chosen() {
    var choices = Choices()
    #expect(titles("ca", programs, choices).first == "Calendar")
    choices.add("Calculator", after: Query("ca"), at: now)
    #expect(titles("ca", programs, choices).first == "Calculator")
    #expect(titles("cal", programs, choices).first == "Calculator")
    #expect(titles("c", programs, choices).first == "Calculator")
    #expect(titles("calendar", programs, choices).first == "Calendar")
    #expect(choices.chosen(at: now) == ["Calculator"])
  }

  @Test func a_habit_wins_from_a_better_fit() {
    var choices = Choices()
    for _ in 0..<3 { choices.add("Photo Booth", after: Query("boo"), at: now) }
    let entries = programs + [entry("Books"), entry("Boo")]
    #expect(titles("boo", entries, choices).first == "Photo Booth")
  }

  @Test func an_old_habit_fades() {
    var choices = Choices()
    choices.add("Calendar", after: Query("ca"), at: now.addingTimeInterval(-3600 * 24 * 400))
    choices.add("Calculator", after: Query("ca"), at: now)
    #expect(titles("ca", programs, choices).first == "Calculator")
  }

  @Test func keeps_a_limited_memory() throws {
    var choices = Choices()
    for number in 0..<1200 {
      choices.add(
        "\(number)", after: Query("text \(number)"), at: now.addingTimeInterval(Double(number)))
    }
    #expect(choices.chosen(at: now).count == 500)
    let data = try JSONEncoder().encode(choices)
    #expect(data.count < 200_000)
    #expect(try JSONDecoder().decode(Choices.self, from: data) == choices)
    for id in choices.chosen(at: now) { choices.forget(id) }
    #expect(choices.isEmpty && choices == Choices())
  }

  @Test func a_file_with_impossible_weights_does_no_harm() throws {
    var choices = Choices()
    choices.add("Calendar", after: Query("ca"), at: now)
    let text = String(decoding: try JSONEncoder().encode(choices), as: UTF8.self)
    for value in ["-1e308", "1e308", "-1"] {
      let changed = text.replacingOccurrences(of: "\"value\":1", with: "\"value\":\(value)")
      #expect(changed != text)
      let read = try JSONDecoder().decode(Choices.self, from: Data(changed.utf8))
      #expect(!titles("ca", programs, read).isEmpty)
    }
  }

  @Test func the_order_never_depends_on_the_order_of_the_entries() {
    var random = Seeded(state: 3)
    let expected = titles("p", programs)
    for _ in 0..<20 { #expect(titles("p", programs.shuffled(using: &random)) == expected) }
  }

  @Test func is_quick_with_many_programs_and_long_text() {
    let many = (0..<1500).map { entry("Program Number \($0) With Long Name") }
    let start = ContinuousClock.now
    for text in ["p", "pro", "pnwln", "zzzz", String(repeating: "pr", count: 5000)] {
      _ = Search.hits(Query(text), in: many, choices: Choices(), at: now)
    }
    // A build without optimization on a busy machine. The budget is measured in the live test.
    #expect(ContinuousClock.now - start < .seconds(20))
  }
}
