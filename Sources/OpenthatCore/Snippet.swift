package import Foundation

/// A short word that becomes a text.
package struct Snippet: Codable, Equatable, Identifiable, Sendable {
  package static let mostText = 100_000
  package static let keywordLengths = 2...32
  package static let most = 2000

  package let id: UUID
  package var name: String
  /// What is typed for it. Without one it is only found in the line.
  package var keyword: String
  package var text: String

  package init(id: UUID = UUID(), name: String, keyword: String, text: String) {
    self.id = id
    self.name = name
    self.keyword = keyword
    self.text = text
  }

  package enum Problem: Equatable, Sendable {
    case keywordLength
    case keywordSpace
    case keywordTaken
    case noText
    case longText

    package var label: String {
      switch self {
      case .keywordLength: "Keyword needs 2 to 32 characters"
      case .keywordSpace: "Keyword cannot have spaces"
      case .keywordTaken: "Keyword is used already"
      case .noText: "No text"
      case .longText: "Text is too long"
      }
    }
  }

  package func problem(among others: [Snippet]) -> Problem? {
    if text.isEmpty { return .noText }
    if text.utf8.count > Self.mostText { return .longText }
    guard !keyword.isEmpty else { return nil }
    if keyword.contains(where: \.isWhitespace) { return .keywordSpace }
    if !Self.keywordLengths.contains(keyword.count) { return .keywordLength }
    let isTaken = others.contains { $0.id != id && $0.keyword == keyword }
    return isTaken ? .keywordTaken : nil
  }

  package var title: String {
    let shown = Shown.line(name.isEmpty ? text : name)
    return shown.isEmpty ? keyword : shown
  }
}

/// Remembers the last few keys, and tells when they are a keyword. Nothing of it is ever written down.
package struct Typing: Sendable {
  package struct Match: Equatable, Sendable {
    package let snippet: Snippet
    /// How many characters have to go, and what of them comes back behind the text.
    package let length: Int
    package let ending: String
  }

  private var recent = ""
  private var byKeyword: [String: Snippet] = [:]
  private var lengths: [Int] = []

  package init(_ snippets: [Snippet] = []) { set(snippets) }

  package var isEmpty: Bool { recent.isEmpty }

  package mutating func set(_ snippets: [Snippet]) {
    let usable = snippets.filter { !$0.keyword.isEmpty && $0.problem(among: []) == nil }
    byKeyword = Dictionary(usable.map { ($0.keyword, $0) }) { first, _ in first }
    lengths = Set(byKeyword.keys.map(\.count)).sorted(by: >)
    recent = ""
  }

  /// Something else happened: a click, an arrow, another program.
  package mutating func forget() { recent = "" }

  package mutating func erase() { if !recent.isEmpty { recent.removeLast() } }

  private static func isWord(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || character == "_"
  }

  package mutating func type(_ text: String) -> Match? {
    for character in text {
      if let match = type(character) { return match }
    }
    return nil
  }

  private mutating func type(_ character: Character) -> Match? {
    // One more than a keyword, for what stands before it, and one for what comes after it.
    let most = (lengths.first ?? 0) + 2
    recent.append(character)
    if recent.count > most { recent.removeFirst(recent.count - most) }
    // A keyword that starts with a sign works at once. One that is a word could be the start of another word.
    if let match = match(recent, ending: "", whole: { !Self.isWord($0) }) { return match }
    guard !Self.isWord(character) else { return nil }
    return match(String(recent.dropLast()), ending: String(character), whole: Self.isWord)
  }

  private mutating func match(_ typed: String, ending: String, whole isKind: (Character) -> Bool)
    -> Match?
  {
    for length in lengths where typed.count >= length {
      let keyword = String(typed.suffix(length))
      guard let snippet = byKeyword[keyword], let first = keyword.first, isKind(first) else {
        continue
      }
      if Self.isWord(first), let before = typed.dropLast(length).last, Self.isWord(before) {
        continue
      }
      recent = ""
      return Match(snippet: snippet, length: length + ending.count, ending: ending)
    }
    return nil
  }
}

/// The text of a snippet with its places filled in.
package struct Expansion: Equatable, Sendable {
  package let text: String
  /// How many characters stand behind the place for the cursor.
  package let behindCursor: Int

  package struct Surroundings: Sendable {
    package let now: Date
    package let locale: Locale
    package let zone: TimeZone
    package let clipboard: String?

    package init(now: Date, locale: Locale, zone: TimeZone, clipboard: String?) {
      self.now = now
      self.locale = locale
      self.zone = zone
      self.clipboard = clipboard
    }
  }

  /// Whether the text wants something from the clipboard.
  package static func needsClipboard(_ text: String) -> Bool { text.contains("{clipboard}") }

  package init(_ template: String, _ around: Surroundings) {
    var result = ""
    var cursor: Int?
    var rest = Substring(template)
    while let open = rest.firstIndex(of: "{") {
      result += rest[..<open]
      rest = rest[open...]
      guard let close = rest.firstIndex(of: "}") else { break }
      let inside = rest[rest.index(after: open)..<close]
      let next = rest.index(after: close)
      if inside == "cursor", cursor == nil {
        cursor = result.count
      } else if inside == "clipboard" {
        result += (around.clipboard ?? "").prefix(Snippet.mostText)
      } else if inside == "uuid" {
        result += UUID().uuidString
      } else if let date = Self.date(String(inside), around) {
        result += date
      } else {
        // Anything else in braces is a part of the text.
        result += "{"
        rest = rest[rest.index(after: open)...]
        continue
      }
      rest = rest[next...]
    }
    result += rest
    text = result
    behindCursor = cursor.map { result.count - $0 } ?? 0
  }

  /// `date`, `time`, `datetime` and `day`, with `format="yyyy-MM-dd"` and `offset="+3d"` when wanted.
  private static func date(_ inside: String, _ around: Surroundings) -> String? {
    guard
      let match = inside.wholeMatch(
        of: /(date|time|datetime|day)((?: (?:format|offset)="[^"]*")*)/)
    else { return nil }
    var date = around.now
    let settings = String(match.2)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = around.zone
    if let offset = settings.firstMatch(of: /offset="([^"]*)"/) {
      for part in offset.1.split(separator: " ") {
        guard let step = part.wholeMatch(of: /([+-]?\d{1,5})([mhdwMy])/),
          let count = Int(step.1), let unit = units[String(step.2)],
          let next = calendar.date(byAdding: unit, value: count, to: date)
        else { return nil }
        date = next
      }
    }
    let writer = DateFormatter()
    writer.locale = around.locale
    writer.timeZone = around.zone
    if let format = settings.firstMatch(of: /format="([^"]*)"/) {
      writer.dateFormat = String(format.1)
    } else {
      switch match.1 {
      case "day": writer.dateFormat = "EEEE"
      case "time": (writer.dateStyle, writer.timeStyle) = (.none, .short)
      case "datetime": (writer.dateStyle, writer.timeStyle) = (.medium, .short)
      default: (writer.dateStyle, writer.timeStyle) = (.medium, .none)
      }
    }
    return writer.string(from: date)
  }

  private static let units: [String: Calendar.Component] = [
    "m": .minute, "h": .hour, "d": .day, "w": .weekOfYear, "M": .month, "y": .year,
  ]
}
