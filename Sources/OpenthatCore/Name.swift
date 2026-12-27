import Foundation

/// A name as it is compared: without case, accents, spaces and signs, but with the places where its words start.
package struct Name: Sendable, Equatable {
  package private(set) var letters: [Unicode.Scalar] = []
  /// The positions in `letters` at which a word starts.
  package private(set) var starts: [Int] = []

  private static let longest = 200
  private static let special: [Character: String] = [
    "ø": "o", "ł": "l", "đ": "d", "ı": "i", "ß": "ss", "æ": "ae", "œ": "oe", "þ": "th", "ð": "d",
  ]

  private enum Sort { case lower, upper, figure, none }

  package init(_ text: String) {
    var before = Sort.none
    let characters = Array(text.prefix(Self.longest))
    for (index, character) in characters.enumerated() {
      let sort = Self.sort(character)
      if sort == .none {
        if !Self.isJoining(character) { before = .none }
        continue
      }
      let next = index + 1 < characters.count ? Self.sort(characters[index + 1]) : .none
      let isStart =
        switch (before, sort) {
        case (.none, _), (.lower, .upper): true
        case (.upper, .upper): next == .lower
        case (.figure, .figure): false
        case (.figure, _), (_, .figure): true
        default: false
        }
      if isStart { starts.append(letters.count) }
      letters += Self.fold(character)
      before = sort
    }
  }

  package var isEmpty: Bool { letters.isEmpty }

  /// The letters of each word.
  package var words: [ArraySlice<Unicode.Scalar>] {
    starts.indices.map { letters[starts[$0]..<end(ofWord: $0)] }
  }

  func end(ofWord index: Int) -> Int {
    index + 1 < starts.count ? starts[index + 1] : letters.count
  }

  private static func sort(_ character: Character) -> Sort {
    if character.isUppercase { return .upper }
    if character.isLetter { return .lower }
    return character.isNumber ? .figure : .none
  }

  private static func isJoining(_ character: Character) -> Bool {
    "'\u{2018}\u{2019}\u{60}\u{B4}\u{200B}\u{200C}\u{200D}\u{200E}\u{200F}\u{AD}".contains(
      character)
  }

  private static func fold(_ character: Character) -> [Unicode.Scalar] {
    if let value = character.asciiValue {
      return [Unicode.Scalar(65...90 ~= value ? value + 32 : value)]
    }
    let folded = String(character).folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    return folded.lowercased().flatMap { (special[$0] ?? String($0)).unicodeScalars }
  }
}
