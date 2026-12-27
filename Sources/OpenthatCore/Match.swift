/// How well typed text fits a name.
package struct Query: Sendable {
  package let text: String
  package let name: Name
  private let words: [ArraySlice<Unicode.Scalar>]

  package static let longest = 200

  package init(_ text: String) {
    self.text = String(text.prefix(Self.longest))
    name = Name(self.text)
    words = self.text.split(separator: " ").map { ArraySlice(Name(String($0)).letters) }
      .filter { !$0.isEmpty }
  }

  package var isEmpty: Bool { name.isEmpty }

  private enum Score {
    static let same = 1000
    static let start = 900
    static let allWords = 820
    static let word = 800
    static let pieces = 740
    static let inside = 500
    static let laterPieces = 450
    static let scattered = 300
    static let mistyped = 200
    static let mostSurplus = 40
  }

  /// A higher number for a better fit, and nothing when it does not fit.
  package func score(_ other: Name) -> Int? {
    guard !isEmpty, let score = fit(other) else { return nil }
    let surplus = other.letters.count - name.letters.count
    return score - min(max(surplus, 0), Score.mostSurplus)
  }

  private func fit(_ other: Name) -> Int? {
    let typed = name.letters
    let letters = other.letters
    if letters.count >= typed.count {
      if letters.starts(with: typed) {
        return letters.count == typed.count ? Score.same : Score.start
      }
      if other.starts.contains(where: { letters[$0...].starts(with: typed) }) { return Score.word }
      if words.count > 1, hasAllWords(other) { return Score.allWords }
      if typed.count > 1 {
        if fitsPieces(typed[...], other, from: 0) {
          return letters[0] == typed[0] ? Score.pieces : Score.laterPieces
        }
        if letters.contains(typed) { return Score.inside }
      }
      if typed.count > 2, let gaps = gaps(other) {
        return max(Score.scattered - 5 * gaps, Score.mistyped + 1)
      }
    }
    return typed.count > 3 && isMistyped(other) ? Score.mistyped : nil
  }

  /// `code vis` fits Visual Studio Code. Each word of the name is used once.
  private func hasAllWords(_ other: Name) -> Bool {
    var free = other.words
    for word in words.sorted(by: { $0.count > $1.count }) {
      guard let index = free.firstIndex(where: { $0.starts(with: word) }) else { return false }
      free.remove(at: index)
    }
    return true
  }

  /// `vscode` and `vsc` are made of the starts of the words of Visual Studio Code.
  private func fitsPieces(
    _ typed: ArraySlice<Unicode.Scalar>, _ other: Name, from first: Int
  ) -> Bool {
    guard let letter = typed.first else { return true }
    for index in first..<max(first, other.starts.count) {
      let start = other.starts[index]
      guard other.letters[start] == letter else { continue }
      let word = other.letters[start..<other.end(ofWord: index)]
      var length = zip(word, typed).prefix { $0 == $1 }.count
      while length > 0 {
        if fitsPieces(typed.dropFirst(length), other, from: index + 1) { return true }
        length -= 1
      }
    }
    return false
  }

  /// How often the typed letters are interrupted, when all are there in order from the start of a word.
  private func gaps(_ other: Name) -> Int? {
    var best: Int?
    for start in other.starts where other.letters[start] == name.letters[0] {
      var (position, gaps) = (start + 1, 0)
      var isWhole = true
      for letter in name.letters.dropFirst() {
        guard let next = other.letters[position...].firstIndex(of: letter) else {
          isWhole = false
          break
        }
        if next != position { gaps += 1 }
        position = next + 1
      }
      if isWhole { best = min(best ?? gaps, gaps) }
    }
    // With a gap at every letter anything fits.
    return best.flatMap { $0 * 2 <= name.letters.count ? $0 : nil }
  }

  /// One letter too many, missing, wrong, or two in the wrong order, at the start of the name.
  private func isMistyped(_ other: Name) -> Bool {
    let typed = name.letters
    let letters = other.letters
    guard letters.first == typed[0] || letters.first == typed[1] else { return false }
    let same = zip(typed, letters).prefix { $0 == $1 }.count
    let rest = typed[same...]
    func fits(_ dropped: Int, _ skipped: Int) -> Bool {
      guard rest.count >= dropped, letters.count >= same + skipped else { return false }
      return letters[(same + skipped)...].starts(with: rest.dropFirst(dropped))
    }
    if fits(1, 0) || fits(0, 1) || fits(1, 1) { return true }
    guard rest.count > 1, letters.count > same + 1 else { return false }
    let first = rest[rest.startIndex]
    let second = rest[rest.startIndex + 1]
    return letters[same] == second && letters[same + 1] == first && fits(2, 2)
  }
}
