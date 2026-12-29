import Foundation

struct Lexer {
  let notation: Notation
  /// The currency where the Mac is.
  let home: String?

  private static let words: Set<String> = Set(
    Parser.functions.keys.map { $0 } + [
      "pi", "e", "tau", "to", "as", "into", "of", "off", "mod", "plus", "minus", "times", "hex",
      "hexadecimal", "bin", "binary", "oct", "octal", "x",
    ])
  private static let signs: [Character: Character] = [
    "+": "+", "-": "-", "−": "-", "–": "-", "*": "*", "×": "*", "·": "*", "/": "/", "÷": "/",
    "^": "^", "%": "%", "(": "(", ")": ")", "!": "!", "√": "√", "=": "=", "→": "→",
  ]
  private static let most = 100
  private static let mostPower = 300
  /// What a four figure number in front of a month or behind it can be, for a date.
  private static let years = 1900...2100
  private static let mostOrder = 100

  /// Everything in the text, or nothing when one part of it has no meaning here.
  func tokens(_ text: String) -> [Token]? {
    let characters = Array(text)
    var tokens: [Token] = []
    var index = 0
    while index < characters.count {
      guard tokens.count < Self.most else { return nil }
      let character = characters[index]
      if character.isWhitespace {
        index += 1
      } else if isFigure(at: index, in: characters) {
        guard let (number, next) = number(at: index, in: characters) else { return nil }
        tokens.append(.number(number))
        index = next
      } else if let code = Units.currencySigns[character] {
        tokens.append(.currency(sign(code)))
        index += 1
      } else if let (unit, next) = unit(at: index, in: characters) {
        tokens.append(unit)
        index = next
      } else if let sign = Self.signs[character] {
        index += 1
        if sign == "*", index < characters.count, Self.signs[characters[index]] == "*" {
          tokens.append(.sign("^"))
          index += 1
        } else if sign == "-", index < characters.count, characters[index] == ">" {
          tokens.append(.sign("→"))
          index += 1
        } else {
          tokens.append(.sign(sign))
        }
      } else if character == "π" {
        tokens.append(.word("pi"))
        index += 1
      } else if character.isLetter {
        var end = index
        while end < characters.count, characters[end].isLetter || characters[end].isNumber {
          end += 1
        }
        guard let word = word(String(characters[index..<end])) else { return nil }
        tokens.append(word)
        index = end
      } else {
        return nil
      }
    }
    return looksLikeLabel(characters) ? nil : tokens
  }

  /// Dates, telephone numbers and the like are no subtraction.
  private func looksLikeLabel(_ characters: [Character]) -> Bool {
    let text = String(characters).trimmingCharacters(in: .whitespaces)
    if text.firstMatch(of: /^(0\d+[- \/]?\d*|\+?\d+( \d+)+)$/) != nil { return true }
    guard text.firstMatch(of: /^\+?\d+([-\/]\d+)+$/) != nil else { return false }
    let separator = text.contains("/") ? "/" : "-"
    guard !text.contains(separator == "/" ? "-" : "/") else { return false }
    let parts = text.drop { $0 == "+" }.split(separator: Character(separator)).map(String.init)
    if text.hasPrefix("+") || parts.count >= 4 { return true }
    // Nobody writes a number with a zero in front.
    if parts.contains(where: { $0.count > 1 && $0.hasPrefix("0") }) { return true }
    let numbers = parts.compactMap { Int($0) }
    guard numbers.count == parts.count else { return true }
    let lengths = parts.map(\.count)
    switch parts.count {
    case 2:
      // A month with its year, or the two halves of a telephone number.
      let (first, second) = (numbers[0], numbers[1])
      if lengths[0] == 4, Self.years ~= first, lengths[1] <= 2, 1...12 ~= second { return true }
      if lengths[1] == 4, Self.years ~= second, lengths[0] <= 2, 1...12 ~= first { return true }
      return separator == "-" && lengths == [3, 4]
    case 3:
      return isDate(numbers, lengths) || separator == "-" && lengths == [3, 3, 4]
    default: return false
    }
  }

  /// Only what can be a day, a month and a year is taken for a date.
  private func isDate(_ numbers: [Int], _ lengths: [Int]) -> Bool {
    let isDay: (Int) -> Bool = { 1...31 ~= $0 }
    let isMonth: (Int) -> Bool = { 1...12 ~= $0 }
    let isTwos = lengths == [2, 2, 2]
    let isYearFirst = lengths[0] == 4 && Self.years ~= numbers[0]
    let isYearLast = lengths[2] == 4 && Self.years ~= numbers[2]
    if isYearFirst || isTwos, lengths[1] <= 2, lengths[2] <= 2,
      isMonth(numbers[1]) && isDay(numbers[2])
    {
      return true
    }
    guard lengths[0] <= 2, lengths[1] <= 2, isYearLast || isTwos else { return false }
    return isDay(numbers[0]) && isMonth(numbers[1]) || isMonth(numbers[0]) && isDay(numbers[1])
  }

  /// The dollar of the country where the Mac is.
  private func sign(_ code: String) -> String {
    guard let home else { return code }
    if code == "USD", ["AUD", "CAD", "NZD", "HKD", "SGD", "MXN"].contains(home) { return home }
    if code == "JPY", home == "CNY" { return home }
    return code
  }

  private func isFigure(at index: Int, in characters: [Character]) -> Bool {
    if isDigit(characters[index]) { return true }
    guard characters[index] == "." || characters[index] == ",", index + 1 < characters.count else {
      return false
    }
    return isDigit(characters[index + 1])
  }

  private func isDigit(_ character: Character) -> Bool {
    character.isASCII && character.isNumber
  }

  private func number(at index: Int, in characters: [Character]) -> (Figure, Int)? {
    if characters[index] == "0", index + 1 < characters.count,
      let radix = ["x": 16, "b": 2, "o": 8][characters[index + 1].lowercased()]
    {
      let digits = characters[(index + 2)...].prefix { $0.isHexDigit }
      let end = index + 2 + digits.count
      if let value = UInt64(String(digits), radix: radix) { return (Figure(Decimal(value)), end) }
      return nil
    }
    var end = index
    var text = ""
    while end < characters.count {
      let character = characters[end]
      if isDigit(character)
        || (character == "." || character == ",") && isFigure(at: end, in: characters)
      {
        text.append(character)
      } else if ["\u{A0}", "\u{202F}", "\u{2009}", "'", "’"].contains(character), !text.isEmpty,
        characters[(end + 1)...].prefix(while: isDigit).count == 3
      {
        // Groups as other programs write them.
      } else {
        break
      }
      end += 1
    }
    guard var value = notation.read(text) else { return nil }
    var near: Double?
    var exact: Decimal?
    if end < characters.count, characters[end] == "e" || characters[end] == "E" {
      var next = end + 1
      var sign = 1
      if next < characters.count, characters[next] == "-" || characters[next] == "+" {
        sign = characters[next] == "-" ? -1 : 1
        next += 1
      }
      let digits = characters[next...].prefix(while: isDigit)
      if let power = Int(String(digits)), power <= Self.mostPower {
        let scaled = Double("\(value)e\(sign * power)")
        guard let scaled, scaled.isFinite,
          scaled.magnitude >= Double.leastNormalMagnitude || value.isZero
        else { return nil }
        near = scaled
        end = next + digits.count
        if value.isZero || value.order + sign * power < Self.mostOrder,
          value.order + sign * power > -Self.mostOrder
        {
          let moved = value * Decimal(sign: .plus, exponent: sign * power, significand: 1)
          if !moved.isNaN, moved.isZero == value.isZero,
            (NSDecimalNumber(decimal: moved).doubleValue - scaled).magnitude
              <= 1e-9 * scaled.magnitude
          {
            exact = moved
          }
        } else {
          exact = nil
        }
        if exact == nil, near != nil, value.isZero { exact = 0 }
      }
    } else if end < characters.count,
      let factor = ["k": 1000, "K": 1000, "M": 1_000_000][characters[end]],
      end + 1 == characters.count || !characters[end + 1].isLetter
    {
      value *= Decimal(factor)
      end += 1
    }
    if let near { return (Figure(exact: exact, near: near), end) }
    return value.isNaN ? nil : (Figure(value), end)
  }

  /// The longest unit that starts here and is not a part of a longer word.
  private func unit(at index: Int, in characters: [Character]) -> (Token, Int)? {
    let rest = characters[index...].prefix(Units.longestSpelling + 1)
    for length in stride(from: min(rest.count, Units.longestSpelling), to: 0, by: -1) {
      let end = index + length
      guard let last = rest.prefix(length).last, !last.isWhitespace else { continue }
      if last.isLetter, end < characters.count, characters[end].isLetter { continue }
      // `m2` is a square metre, and `m 2` or `m/2` are not.
      if last.isNumber, end < characters.count, characters[end].isNumber { continue }
      let spelling = String(characters[index..<end])
      if let unit = Units.named(spelling) { return (.unit(unit), end) }
    }
    return nil
  }

  private func word(_ text: String) -> Token? {
    let lower = text.lowercased()
    if Self.words.contains(lower) { return .word(lower) }
    if let code = Units.currencyNames[lower] { return .currency(sign(code)) }
    if text.count == 3, Locale.commonISOCurrencyCodes.contains(text.uppercased()) {
      return .currency(text.uppercased())
    }
    return nil
  }
}
