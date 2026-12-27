package import Foundation

package enum Kind: String, Sendable, Codable, CaseIterable {
  case application
  case setting
  case command
  case snippet
  case window
  case file
}

/// Something that can be found and opened.
package struct Entry: Sendable, Equatable, Identifiable {
  package let id: String
  package let kind: Kind
  package let title: String
  /// Where it is, or what it is.
  package let detail: String
  package let url: URL
  /// What the symbol is taken from, when that is not `url`.
  package let symbol: URL?
  package let names: [Name]

  package init(
    id: String, kind: Kind, title: String, detail: String, url: URL, symbol: URL? = nil,
    otherNames: [String] = []
  ) {
    self.id = id
    self.kind = kind
    self.title = title
    self.detail = detail
    self.url = url
    self.symbol = symbol
    var names: [Name] = []
    for text in [title] + otherNames {
      var forms = [text]
      if !text.unicodeScalars.allSatisfy(\.isASCII),
        let latin = text.applyingTransform(
          StringTransform("Any-Latin; Latin-ASCII"), reverse: false)
      {
        forms.append(latin)
      }
      for name in forms.map(Name.init) where !name.isEmpty && !names.contains(name) {
        names.append(name)
      }
    }
    self.names = names
  }
}

package struct Hit: Sendable, Equatable, Identifiable {
  package let entry: Entry
  package let score: Int
  package var id: String { entry.id }
}

package enum Search {
  package static let mostHits = 50
  /// A name that is not the one on the screen counts a little less.
  private static let otherName = 10

  /// The entries that fit, the best first.
  package static func hits(
    _ query: Query, in entries: [Entry], choices: Choices, at now: Date
  ) -> [Hit] {
    guard !query.isEmpty else { return [] }
    let bonus = choices.bonus(for: query, at: now)
    var hits: [Hit] = []
    for entry in entries {
      var best: Int?
      for (index, name) in entry.names.enumerated() {
        guard let score = query.score(name) else { continue }
        best = max(best ?? .min, score - min(index, 1) * otherName)
      }
      guard let best else { continue }
      hits.append(Hit(entry: entry, score: best + place(entry.kind) + (bonus[entry.id] ?? 0)))
    }
    return Array(hits.sorted(by: isBefore).prefix(mostHits))
  }

  package static func isBefore(_ first: Hit, _ second: Hit) -> Bool {
    if first.score != second.score { return first.score > second.score }
    let order = first.entry.title.localizedStandardCompare(second.entry.title)
    return order == .orderedSame ? first.id < second.id : order == .orderedAscending
  }

  private static func place(_ kind: Kind) -> Int {
    switch kind {
    case .application: 30
    case .command, .snippet, .window: 20
    case .setting: 0
    case .file: -150
    }
  }
}
