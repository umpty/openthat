import Foundation
import Testing

@testable import OpenthatCore

struct SnippetTests {
  private static let sign = Snippet(name: "Address", keyword: ";ad", text: "Harbor Street 14")
  private static let longer = Snippet(name: "Admin", keyword: ";admin", text: "x")
  private static let word = Snippet(name: "Regards", keyword: "rgds", text: "Kind regards")

  private func matches(_ text: String, _ snippets: [Snippet] = [sign, word]) -> [Typing.Match] {
    var typing = Typing(snippets)
    return text.compactMap { typing.type(String($0)) }
  }

  @Test func a_sign_works_at_once_and_a_word_when_it_is_whole() {
    #expect(matches("to ;ad").map(\.length) == [3])
    #expect(matches("rgds").isEmpty)
    #expect(
      matches("ok rgds,") == [Typing.Match(snippet: Self.word, length: 5, ending: ",")])
    #expect(matches("rgds ").count == 1)
    #expect(matches("argds rgdsx rgds_ RGDS ").isEmpty)
    #expect(matches("a;ad;ad").count == 2)
  }

  @Test func the_longest_keyword_that_was_typed_wins() {
    let other = Snippet(name: "", keyword: "x;ad", text: "y")
    #expect(matches(";ad", [Self.sign, Self.longer]).map(\.snippet) == [Self.sign])
    var typing = Typing([Self.sign, other])
    #expect(typing.type("x;ad")?.snippet == Self.sign)
  }

  @Test func forgets_when_something_else_happens() {
    var typing = Typing([Self.sign])
    #expect(typing.type(";a") == nil)
    typing.forget()
    #expect(typing.isEmpty && typing.type("d") == nil)
    #expect(typing.type(";ax") == nil)
    typing.erase()
    #expect(typing.type("d") != nil && typing.isEmpty)
  }

  @Test func remembers_only_as_much_as_a_keyword_is_long() {
    var typing = Typing([Self.sign])
    _ = typing.type("my password is swordfish and more")
    #expect(!"\(typing)".contains("sword") && !"\(typing)".contains("fish"))
    var none = Typing([])
    _ = none.type("secret")
    #expect(!"\(none)".contains("secret"))
  }

  @Test func says_what_is_wrong_with_one() {
    let others = [Self.sign, Self.word]
    func problem(_ keyword: String, _ text: String = "x") -> Snippet.Problem? {
      Snippet(name: "", keyword: keyword, text: text).problem(among: others)
    }
    #expect(problem("") == nil && problem(";ok") == nil && Self.sign.problem(among: others) == nil)
    #expect(problem(";ad") == .keywordTaken && problem("a b") == .keywordSpace)
    #expect(
      problem("a") == .keywordLength && problem(String(repeating: "a", count: 33)) == .keywordLength
    )
    #expect(problem(";ok", "") == .noText)
    #expect(problem(";ok", String(repeating: "a", count: Snippet.mostText + 1)) == .longText)
    #expect(matches("a b ", [Snippet(name: "", keyword: "a b", text: "x")]).isEmpty)
    #expect(Snippet(name: "", keyword: ";k", text: "one\ntwo").title == "one two")
  }

  private func expand(_ text: String, _ clipboard: String? = nil) throws -> Expansion {
    Expansion(
      text,
      .init(
        now: Date(timeIntervalSince1970: 1_798_380_600), locale: Locale(identifier: "en_GB"),
        zone: try #require(TimeZone(identifier: "UTC")), clipboard: clipboard))
  }

  @Test(arguments: [
    ("on {date}", "on 27 Dec 2026"), ("{time}", "14:10"), ("{day}", "Sunday"),
    ("{datetime}", "27 Dec 2026 at 14:10"), ("{date format=\"yyyy-MM-dd\"}", "2026-12-27"),
    ("{date format=\"yyyy-MM-dd\" offset=\"+5d\"}", "2027-01-01"),
    ("{time offset=\"-1h +5m\"}", "13:15"), ("{date offset=\"soon\"}", "{date offset=\"soon\"}"),
    ("{clipboard}!", "[{date}]!"), ("a {b} {", "a {b} {"), ("{{date}}", "{27 Dec 2026}"),
    ("if (x) { return }", "if (x) { return }"), ("", ""),
  ])
  func fills_in_its_places(_ text: String, _ expected: String) throws {
    // What comes from the clipboard is not filled in again.
    #expect(try expand(text, "[{date}]").text == expected)
  }

  @Test func puts_the_cursor_where_it_belongs() throws {
    let expansion = try expand("Dear {cursor},\n\nRegards {cursor}")
    #expect(expansion.text == "Dear ,\n\nRegards {cursor}" && expansion.behindCursor == 19)
    #expect(try expand("é👍🏽{cursor}👍🏽").behindCursor == 1)
    #expect(try expand("plain").behindCursor == 0)
    #expect(try expand("{clipboard}{uuid}").text.count == 36)
    #expect(Expansion.needsClipboard("a{clipboard}") && !Expansion.needsClipboard("a"))
  }
}
