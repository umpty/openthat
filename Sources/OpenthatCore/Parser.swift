import Foundation

struct Parser {
  private struct Term {
    var quantity: Quantity
    /// Whether it was written as a percentage, which adds a part of what stands before it.
    var isPercent = false
  }

  static let functions: [String: @Sendable (Double) -> Double] = [
    "sqrt": { $0.squareRoot() }, "cbrt": { cbrt($0) }, "ln": { log($0) }, "log": { log10($0) },
    "log2": { log2($0) }, "exp": { exp($0) }, "abs": { abs($0) }, "round": { $0.rounded() },
    "floor": { $0.rounded(.down) }, "ceil": { $0.rounded(.up) }, "sin": { sin($0) },
    "cos": { cos($0) }, "tan": { tan($0) },
    "asin": { asin($0) }, "acos": { acos($0) }, "atan": { atan($0) },
  ]
  /// These keep every figure of a number that a `Double` could not hold.
  private static func exactly(_ name: String, _ value: Decimal) -> Figure? {
    switch name {
    case "abs": Figure(value.magnitude)
    case "round": Figure(value.rounded(.plain))
    case "floor": Figure(value.rounded(.down))
    case "ceil": Figure(value.rounded(.up))
    default: nil
    }
  }

  private static let turning: Set<String> = ["sin", "cos", "tan"]
  private static let constants: [String: String] = [
    "pi": "3.14159265358979323846264338327950288420",
    "tau": "6.28318530717958647692528676655900576839",
    "e": "2.71828182845904523536028747135266249776",
  ]
  private static let deepest = 40

  private static let halfPi = (Figure(text: constants["pi"] ?? "")?.exact ?? 0) / 2
  /// What stays of an angle that is a whole number of quarter turns, as far as pi is known.
  private static let certain: Decimal = Decimal(sign: .plus, exponent: -30, significand: 1)

  /// Sine, cosine and tangent, with the angle taken back to the quarter turn that is nearest, so that `sin(pi)` is
  /// nothing and `tan(pi/2)` is nothing at all. An angle that is only known in `Double` has no sure answer near one.
  private static func turn(_ name: String, _ angle: Figure) -> Figure? {
    guard let exact = angle.exact, exact.magnitude >= 1, exact.magnitude < 1e12, halfPi > 0 else {
      guard let function = functions[name] else { return nil }
      let value = function(angle.near)
      return angle.near.magnitude > 1 && value.magnitude < 1e-8 ? nil : Figure(value)
    }
    let count = (exact / halfPi).rounded(.plain)
    let rest = exact - count * halfPi
    let isWhole = rest.magnitude < certain
    let small = isWhole ? 0 : NSDecimalNumber(decimal: rest).doubleValue
    let quarter = Int(
      NSDecimalNumber(decimal: count).doubleValue.truncatingRemainder(dividingBy: 4))
    let place = (quarter + 4) % 4
    let value: Double
    switch (name, place % 2 == 0) {
    case ("sin", true): value = (place == 0 ? 1 : -1) * sin(small)
    case ("sin", false): value = (place == 1 ? 1 : -1) * cos(small)
    case ("cos", true): value = (place == 0 ? 1 : -1) * cos(small)
    case ("cos", false): value = (place == 3 ? 1 : -1) * sin(small)
    case (_, true): value = tan(small)
    default:
      guard small != 0 else { return nil }
      value = -1 / tan(small)
    }
    return Figure(value)
  }

  private let tokens: [Token]
  private let money: (String) -> Unit?
  private var index = 0
  private var depth = 0
  /// Whether there was more than a number.
  private(set) var hasCalculated = false
  private(set) var isPlainMeasure = true

  init(tokens: [Token], money: @escaping (String) -> Unit?) {
    self.tokens = tokens
    self.money = money
  }

  private var next: Token? { index < tokens.count ? tokens[index] : nil }

  private mutating func take(_ sign: Character) -> Bool {
    guard next == .sign(sign) else { return false }
    index += 1
    return true
  }

  private mutating func take(word: String) -> Bool {
    guard next == .word(word) else { return false }
    index += 1
    return true
  }

  mutating func parse() -> Quantity? {
    guard let result = sum() else { return nil }
    if case .sign("=") = next, index + 1 == tokens.count { index += 1 }
    return index == tokens.count ? result.quantity : nil
  }

  private mutating func calculated() {
    hasCalculated = true
    isPlainMeasure = false
  }

  private mutating func sum() -> Term? {
    depth += 1
    defer { depth -= 1 }
    guard depth < Self.deepest, var left = product() else { return nil }
    while true {
      let isPlus = take("+") || take(word: "plus")
      guard isPlus || take("-") || take(word: "minus") else { return left }
      calculated()
      guard var right = product() else { return nil }
      if right.isPercent, !left.isPercent {
        guard let part = left.quantity.figure.multiplied(by: right.quantity.figure) else {
          return nil
        }
        right.quantity = Quantity(figure: part, unit: left.quantity.unit)
        right.isPercent = false
      }
      guard let result = Self.add(left.quantity, right.quantity, isPlus) else { return nil }
      left = Term(quantity: result)
    }
  }

  private static func add(_ left: Quantity, _ right: Quantity, _ isPlus: Bool) -> Quantity? {
    var other = right.figure
    switch (left.unit, right.unit) {
    case (nil, nil): break
    case (let to?, let from?):
      // Two temperatures have no sum.
      guard to.dimension != .temperature, !to.isReciprocal, !from.isReciprocal,
        let converted = from.convert(other, to: to)
      else { return nil }
      other = converted
    default: return nil
    }
    let figure = isPlus ? left.figure.adding(other) : left.figure.subtracting(other)
    return figure.map { Quantity(figure: $0, unit: left.unit) }
  }

  private mutating func product() -> Term? {
    guard var left = factor() else { return nil }
    while let token = next {
      switch token {
      case .sign("*"), .word("x"), .word("times"):
        index += 1
        guard let right = factor(), let result = Self.multiply(left.quantity, right.quantity) else {
          return nil
        }
        left = Term(quantity: result)
      case .sign("/"):
        index += 1
        guard let right = factor(), let result = Self.divide(left.quantity, right.quantity) else {
          return nil
        }
        left = Term(quantity: result)
      case .word("mod"), .sign("%"):
        index += 1
        guard let right = factor(), left.quantity.unit == nil, right.quantity.unit == nil,
          let rest = left.quantity.figure.rest(of: right.quantity.figure)
        else { return nil }
        left = Term(quantity: Quantity(figure: rest))
      case .word("of"), .word("off"):
        guard left.isPercent else { return nil }
        index += 1
        guard let right = factor() else { return nil }
        var share = left.quantity
        if token == .word("off") {
          guard let kept = Figure(1).subtracting(share.figure) else { return nil }
          share.figure = kept
        }
        guard let result = Self.multiply(share, right.quantity) else { return nil }
        left = Term(quantity: result)
      case .sign("("), .word("pi"), .word("tau"), .sign("√"):
        guard let right = factor(), let result = Self.multiply(left.quantity, right.quantity) else {
          return nil
        }
        left = Term(quantity: result)
      case .word(let name) where Self.functions[name] != nil:
        guard let right = factor(), let result = Self.multiply(left.quantity, right.quantity) else {
          return nil
        }
        left = Term(quantity: result)
      default: return left
      }
      calculated()
    }
    return left
  }

  private static func multiply(_ left: Quantity, _ right: Quantity) -> Quantity? {
    guard left.unit == nil || right.unit == nil else { return nil }
    let unit = left.unit ?? right.unit
    guard unit?.dimension != .temperature else { return nil }
    return left.figure.multiplied(by: right.figure).map { Quantity(figure: $0, unit: unit) }
  }

  private static func divide(_ left: Quantity, _ right: Quantity) -> Quantity? {
    if let from = right.unit {
      guard let to = left.unit, to.dimension != .temperature,
        let other = from.convert(right.figure, to: to)
      else { return nil }
      return left.figure.divided(by: other).map { Quantity(figure: $0) }
    }
    guard left.unit?.dimension != .temperature else { return nil }
    return left.figure.divided(by: right.figure).map { Quantity(figure: $0, unit: left.unit) }
  }

  private mutating func factor() -> Term? {
    depth += 1
    defer { depth -= 1 }
    guard depth < Self.deepest else { return nil }
    if take("-") {
      guard var term = factor(), let negative = term.quantity.figure.negative else { return nil }
      term.quantity.figure = negative
      return term
    }
    if take("+") { return factor() }
    return power()
  }

  private mutating func power() -> Term? {
    guard var base = measure() else { return nil }
    if take("^") {
      calculated()
      guard base.quantity.unit == nil, let exponent = factor(), exponent.quantity.unit == nil,
        let result = base.quantity.figure.raised(to: exponent.quantity.figure)
      else { return nil }
      base = Term(quantity: Quantity(figure: result))
    }
    return base
  }

  /// A value with what stands directly behind it.
  private mutating func measure() -> Term? {
    var code: String?
    if case .currency(let sign) = next {
      code = sign
      index += 1
    }
    guard var figure = value() else { return nil }
    var isPercent = false
    while true {
      if take("!") {
        guard let result = figure.figure.factorial, figure.unit == nil else { return nil }
        figure.figure = result
        calculated()
      } else if next == .sign("%"), !isPercent, !startsValue(at: index + 1), figure.unit == nil {
        index += 1
        guard let part = figure.figure.divided(by: Figure(100)) else { return nil }
        figure.figure = part
        isPercent = true
        calculated()
      } else {
        break
      }
    }
    if let code {
      guard figure.unit == nil, !isPercent, let unit = money(code) else { return nil }
      figure.unit = unit
    } else if figure.unit == nil, !isPercent {
      guard let result = units(behind: figure) else { return nil }
      figure = result
    }
    return Term(quantity: figure, isPercent: isPercent)
  }

  private func startsValue(at index: Int) -> Bool {
    guard index < tokens.count else { return false }
    switch tokens[index] {
    case .number, .sign("("): return true
    default: return false
    }
  }

  /// `5 ft 11 in` and `1h 30min` are one length and one time.
  private mutating func units(behind first: Quantity) -> Quantity? {
    guard var result = unit(behind: first) else { return nil }
    guard var last = result.unit else { return result }
    while case .number(let number) = next, last.dimension != .currency {
      index += 1
      let part: Quantity
      if case .unit(let unit) = next, unit.dimension == last.dimension, unit.factor < last.factor {
        index += 1
        last = unit
        part = Quantity(figure: number, unit: unit)
      } else if next == nil || next?.isWish == true, let smaller = Self.smaller[last.symbol],
        let unit = Units.named(smaller)
      {
        last = unit
        part = Quantity(figure: number, unit: unit)
      } else {
        return nil
      }
      guard let sum = Self.add(result, part, true) else { return nil }
      result = sum
    }
    return result
  }

  private static let smaller = ["ft": "in", "h": "min", "lb": "oz", "st": "lb"]

  private mutating func unit(behind quantity: Quantity) -> Quantity? {
    var result = quantity
    if case .unit(let unit) = next {
      result.unit = unit
      index += 1
    } else if case .currency(let code) = next {
      guard let unit = money(code) else { return nil }
      result.unit = unit
      index += 1
    }
    return result
  }

  private mutating func value() -> Quantity? {
    guard let token = next else { return nil }
    index += 1
    switch token {
    case .number(let number): return Quantity(figure: number)
    case .sign("("):
      index -= 1
      return bracket()?.quantity
    case .sign("√"):
      calculated()
      guard let term = next == .sign("(") ? bracket() : factor() else { return nil }
      return apply("sqrt", to: term.quantity)
    case .word(let name):
      if let constant = Self.constants[name] {
        return Figure(text: constant).map { Quantity(figure: $0) }
      }
      calculated()
      // A bracket is the whole argument, so that `ln(10)^2` is the square of a logarithm.
      guard Self.functions[name] != nil, let term = next == .sign("(") ? bracket() : power() else {
        return nil
      }
      var argument = term.quantity
      // A unit right behind the bracket can only be the one of the angle, and a function that has no angle gives no
      // answer with one, instead of one for another sum.
      if let behind = next, !behind.isWish, behind.isUnit {
        guard Self.turning.contains(name), argument.unit == nil, case .unit(let unit) = behind,
          unit.dimension == .angle
        else { return nil }
        argument.unit = unit
        index += 1
      }
      return apply(name, to: argument)
    default: return nil
    }
  }

  private mutating func bracket() -> Term? {
    guard take("("), let inside = sum(), take(")") || index == tokens.count else { return nil }
    return inside
  }

  private func apply(_ name: String, to quantity: Quantity) -> Quantity? {
    guard let function = Self.functions[name] else { return nil }
    var argument = quantity.figure
    if let unit = quantity.unit {
      guard Self.turning.contains(name), let radians = Units.named("rad"),
        let turned = unit.convert(argument, to: radians)
      else { return nil }
      argument = turned
    }
    if quantity.unit == nil, let exact = argument.exact, let result = Self.exactly(name, exact) {
      return Quantity(figure: result)
    }
    let figure =
      Self.turning.contains(name) ? Self.turn(name, argument) : Figure(function(argument.near))
    guard let result = figure else { return nil }
    // The root of 144 is exactly 12.
    if let whole = result.whole { return Quantity(figure: Figure(Decimal(whole))) }
    return Quantity(figure: result)
  }
}
