package import Foundation

/// What was chosen after which text, so that the same comes first the next time.
package struct Choices: Codable, Equatable, Sendable {
  private struct Weight: Codable, Equatable, Sendable {
    var value: Double
    var date: Date

    /// A file that was changed can have any number, and more than this makes no difference.
    private static let most = 1000.0

    func now(_ now: Date) -> Double {
      min(max(value, 0), Self.most)
        * pow(0.5, max(0, now.timeIntervalSince(date)) / Choices.halfLife)
    }
  }

  private static let halfLife: TimeInterval = 30 * 24 * 3600
  private static let mostTexts = 500
  private static let mostEntries = 500
  private static let longestText = 32
  private static let mostForText = 600.0
  private static let mostOverall = 80.0
  /// How much a choice counts for a text that is shorter or longer than the one it was made with.
  private static let related = 0.5

  private var texts: [String: [String: Weight]] = [:]
  private var entries: [String: Weight] = [:]

  package init() {}

  package var isEmpty: Bool { entries.isEmpty }

  private static func key(_ query: Query) -> String {
    var key = String.UnicodeScalarView()
    key.append(contentsOf: query.name.letters.prefix(longestText))
    return String(key)
  }

  package mutating func add(_ id: String, after query: Query, at now: Date) {
    entries[id] = Weight(value: (entries[id]?.now(now) ?? 0) + 1, date: now)
    let key = Self.key(query)
    if !key.isEmpty {
      texts[key, default: [:]][id] = Weight(
        value: (texts[key]?[id]?.now(now) ?? 0) + 1, date: now)
    }
    trim(now)
  }

  package mutating func forget(_ id: String) {
    entries[id] = nil
    for key in texts.keys { texts[key]?[id] = nil }
    texts = texts.filter { !$0.value.isEmpty }
  }

  private mutating func trim(_ now: Date) {
    if entries.count > Self.mostEntries,
      let least = entries.min(by: { ($0.value.now(now), $0.key) < ($1.value.now(now), $1.key) })
    {
      forget(least.key)
    }
    if texts.count > Self.mostTexts {
      func newest(_ choices: [String: Weight]) -> Date {
        choices.values.map(\.date).max() ?? .distantPast
      }
      if let oldest = texts.min(by: { (newest($0.value), $0.key) < (newest($1.value), $1.key) }) {
        texts[oldest.key] = nil
      }
    }
  }

  /// What the choices so far add to the score of each entry for this text.
  package func bonus(for query: Query, at now: Date) -> [String: Int] {
    let typed = Self.key(query)
    var weights: [String: Double] = [:]
    if !typed.isEmpty {
      for (text, choices) in texts where text.hasPrefix(typed) || typed.hasPrefix(text) {
        let share = text == typed ? 1 : Self.related
        for (id, weight) in choices { weights[id, default: 0] += share * weight.now(now) }
      }
    }
    var result: [String: Int] = [:]
    for (id, weight) in entries {
      let overall = Self.mostOverall * (1 - pow(0.5, weight.now(now) / 4))
      let forText = Self.mostForText * (1 - pow(0.5, weights[id] ?? 0))
      result[id] = Int(overall + forText)
    }
    return result
  }

  /// Everything that was chosen, what is used most first.
  package func chosen(at now: Date) -> [String] {
    entries.map { ($0.key, $0.value.now(now)) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }.map(\.0)
  }
}
