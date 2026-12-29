package import Foundation

/// Reads a calculation or a measure, and nothing that only looks like one.
package struct Calculator: Sendable {
  package struct Answer: Equatable, Sendable {
    /// For the screen, with its unit.
    package let text: String
    /// For another program: only the number, without groups.
    package let copy: String
    /// The day of the rates, when it is about money.
    package let day: DateComponents?
  }

  package enum Outcome: Equatable, Sendable {
    case answer(Answer)
    /// It is about money, and there are no rates yet.
    case needsRates
  }

  package static let longest = 200

  private let locale: Locale
  private let rates: Rates?

  package init(locale: Locale, rates: Rates?) {
    self.locale = locale
    self.rates = rates
  }

  package func outcome(of text: String) -> Outcome? {
    guard text.utf8.count <= Self.longest else { return nil }
    let notation = Notation(locale)
    let currency = locale.currency?.identifier
    guard let tokens = Lexer(notation: notation, home: currency).tokens(text) else { return nil }
    let asksForMoney = tokens.contains { if case .currency = $0 { true } else { false } }
    if asksForMoney, rates == nil {
      // A made up rate tells whether the rest of it can be calculated at all.
      return result(tokens, notation) { Unit(symbol: $0, dimension: .currency, factor: 1) } == nil
        ? nil : .needsRates
    }
    return result(tokens, notation) { rates?.unit($0) }.map(Outcome.answer)
  }

  private func result(_ tokens: [Token], _ notation: Notation, _ money: @escaping (String) -> Unit?)
    -> Answer?
  {
    for index in tokens.indices.dropFirst().reversed() where tokens[index].isWish {
      guard index + 2 == tokens.count, let wish = Wish(tokens[index + 1], money) else { continue }
      var parser = Parser(tokens: Array(tokens[..<index]), money: money)
      if let quantity = parser.parse() { return answer(quantity, as: wish, notation) }
    }
    var parser = Parser(tokens: tokens, money: money)
    guard let quantity = parser.parse() else { return nil }
    if let unit = quantity.unit, parser.isPlainMeasure {
      guard let other = counterpart(of: unit, money) else { return nil }
      return answer(quantity, as: .unit(other), notation)
    }
    guard parser.hasCalculated else { return nil }
    return answer(quantity, as: nil, notation)
  }

  private func counterpart(of unit: Unit, _ money: (String) -> Unit?) -> Unit? {
    if unit.dimension == .currency {
      let home = locale.currency.flatMap { money($0.identifier) }
      return home?.symbol == unit.symbol ? nil : home
    }
    return Units.counterpart(of: unit, prefersMetric: locale.measurementSystem == .metric)
  }

  private enum Wish {
    case unit(Unit)
    case base(Int, String)

    init?(_ token: Token, _ money: (String) -> Unit?) {
      switch token {
      case .unit(let unit): self = .unit(unit)
      case .currency(let code):
        guard let unit = money(code) else { return nil }
        self = .unit(unit)
      case .word("hex"), .word("hexadecimal"): self = .base(16, "0x")
      case .word("binary"), .word("bin"): self = .base(2, "0b")
      case .word("octal"), .word("oct"): self = .base(8, "0o")
      default: return nil
      }
    }
  }

  private func answer(_ quantity: Quantity, as wish: Wish?, _ notation: Notation) -> Answer? {
    switch wish {
    case .base(let radix, let prefix):
      guard quantity.unit == nil, let whole = quantity.figure.whole else { return nil }
      let digits = String(whole.magnitude, radix: radix).uppercased()
      let text = (whole < 0 ? "-" : "") + prefix + digits
      return Answer(text: text, copy: text, day: nil)
    case .unit(let unit):
      guard let from = quantity.unit, let value = from.convert(quantity.figure, to: unit) else {
        return nil
      }
      return answer(value, unit, isConverted: from != unit, notation)
    case nil:
      return answer(quantity.figure, quantity.unit, isConverted: false, notation)
    }
  }

  private func answer(_ figure: Figure, _ unit: Unit?, isConverted: Bool, _ notation: Notation)
    -> Answer?
  {
    let isMoney = unit?.dimension == .currency
    var places: Int?
    if let value = figure.decimal {
      if isMoney {
        // A thousandth of a cent still shows its first figures.
        places = value.isZero || value.order >= -2 ? 2 : 1 - value.order
      } else if isConverted, figure.exact == nil || -value.exponent > 4 {
        let wanted = max(2, 5 - value.order)
        places = min(wanted, max(0, -value.rounded(.plain, places: wanted).exponent))
      }
    }
    guard let (shown, plain) = notation.write(figure, places: places) else { return nil }
    let end = unit.map { $0.symbol == "°" ? "°" : " \($0.symbol)" } ?? ""
    return Answer(text: shown + end, copy: plain, day: isMoney ? rates?.day : nil)
  }
}

struct Quantity {
  var figure: Figure
  var unit: Unit?
}

enum Token: Equatable {
  case number(Figure)
  case unit(Unit)
  case currency(String)
  case word(String)
  case sign(Character)

  var isUnit: Bool {
    switch self {
    case .unit, .currency: true
    default: false
    }
  }

  /// Whether a wished unit can follow it.
  var isWish: Bool {
    switch self {
    case .word("to"), .word("as"), .word("into"), .sign("="), .sign("→"): true
    case .unit(let unit): unit.symbol == "in"
    default: false
    }
  }
}
