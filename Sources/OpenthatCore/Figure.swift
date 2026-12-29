import Foundation

/// A number that stays exact for as long as it can.
struct Figure: Equatable {
  /// Nothing when the number has no exact form.
  let exact: Decimal?
  let near: Double

  init(_ value: Decimal) {
    exact = value.isNaN ? nil : value
    near = NSDecimalNumber(decimal: value).doubleValue
  }

  init(exact: Decimal?, near: Double) {
    self.exact = exact
    self.near = near
  }

  init?(_ value: Double) {
    // A number that small has lost most of its figures.
    guard value.isFinite, value == 0 || value.magnitude >= Double.leastNormalMagnitude else {
      return nil
    }
    exact = nil
    near = value
  }

  init?(text: String) {
    guard let value = Decimal(string: text, locale: Self.plain) else { return nil }
    self.init(value)
  }

  static let plain = Locale(identifier: "en_US_POSIX")

  var isZero: Bool { near == 0 }
  var whole: Int? {
    guard near.magnitude < 1e15, near == near.rounded() else { return nil }
    return Int(near)
  }

  /// The exact form, or the closest one with the figures that a `Double` has for sure.
  var decimal: Decimal? {
    exact ?? Decimal(string: near.description, locale: Self.plain)
  }

  /// Whether the exact result and the one in `Double` are the same number, apart from rounding.
  /// The exponent of a `Decimal` has 8 bits and turns around instead of becoming undefined.
  private static func agree(_ exact: Decimal, _ near: Double, scale: Double = 0) -> Bool {
    guard !exact.isNaN, near.isFinite else { return false }
    let value = NSDecimalNumber(decimal: exact).doubleValue
    let room = 1e-12 * max(value.magnitude, near.magnitude, scale)
    return (value - near).magnitude <= room
  }

  /// The division of a `Decimal` keeps as few as nine figures when the divisor has many, so the result is checked.
  private static func quotient(_ left: Decimal, _ right: Decimal) -> Decimal {
    let result = left / right
    guard !result.isNaN else { return result }
    let rest = left - result * right
    return rest.magnitude <= left.magnitude * 1e-30 ? result : .nan
  }

  private static func approximately(_ value: Decimal) -> Double {
    NSDecimalNumber(decimal: value).doubleValue.magnitude
  }

  private func combine(
    _ other: Figure, scale: Bool = false, underflows: Bool = false,
    _ exactly: (Decimal, Decimal) -> Decimal, _ nearly: (Double, Double) -> Double
  ) -> Figure? {
    let approximate = nearly(near, other.near)
    // Something that is not nothing has no answer when it is too small for a `Double`.
    if underflows, approximate == 0, near != 0, other.near != 0 { return nil }
    if let exact, let other = other.exact {
      let result = exactly(exact, other)
      let spread = scale ? near.magnitude + Self.approximately(other) : 0
      if Self.agree(result, approximate, scale: spread) { return Figure(result) }
    }
    return Figure(approximate)
  }

  func adding(_ other: Figure) -> Figure? { combine(other, scale: true, +, +) }
  func subtracting(_ other: Figure) -> Figure? { combine(other, scale: true, -, -) }
  func multiplied(by other: Figure) -> Figure? { combine(other, underflows: true, *, *) }
  func divided(by other: Figure) -> Figure? {
    other.isZero ? nil : combine(other, underflows: true, Self.quotient, /)
  }
  var negative: Figure? { Figure(0).subtracting(self) }

  /// The rest has the sign of the divisor, as in a clock.
  func rest(of other: Figure) -> Figure? {
    guard !other.isZero, let quotient = divided(by: other)?.exact, let exact, let by = other.exact
    else { return nil }
    let floor = quotient.rounded(.down)
    let result = exact - floor * by
    // A quotient that was cut off has no certain rest.
    guard result.magnitude < by.magnitude else { return nil }
    return Figure(result)
  }

  func raised(to other: Figure) -> Figure? {
    let approximate = pow(near, other.near)
    if approximate == 0, near != 0, other.near.isFinite { return nil }
    if let exact, let count = other.whole, count.magnitude <= 1000 {
      var result = Decimal(1)
      for _ in 0..<count.magnitude {
        result *= exact
        if result.isNaN { break }
      }
      if !result.isNaN {
        let power = count < 0 ? (result.isZero ? nil : Self.quotient(1, result)) : result
        if let power, Self.agree(power, approximate) { return Figure(power) }
      }
    }
    return Figure(approximate)
  }

  var factorial: Figure? {
    guard let whole, 0...170 ~= whole else { return nil }
    return (1...max(whole, 1)).reduce(Figure(1)) { result, next in
      result.flatMap { $0.multiplied(by: Figure(Decimal(next))) }
    }
  }
}

extension Decimal {
  func rounded(_ mode: NSDecimalNumber.RoundingMode, places: Int = 0) -> Decimal {
    let handler = NSDecimalNumberHandler(
      roundingMode: mode, scale: Int16(clamping: places), raiseOnExactness: false,
      raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false)
    return NSDecimalNumber(decimal: self).rounding(accordingToBehavior: handler).decimalValue
  }

  /// The power of ten of the first figure.
  var order: Int {
    guard !isZero else { return 0 }
    return significand.description.count - 1 + exponent
  }
}

/// How numbers are written where the Mac is.
struct Notation {
  let point: Character
  let group: Character

  init(_ locale: Locale) {
    point = locale.decimalSeparator?.first ?? "."
    let separator = locale.groupingSeparator?.first ?? ","
    group = separator == point ? (point == "," ? "." : ",") : separator
  }

  private static let mostFigures = 12
  private static let mostExactPlaces = 10
  private static let widest = 21
  private static let leastGrouped = 5

  /// The number with groups for reading, and without them for another program.
  func write(_ figure: Figure, places: Int? = nil) -> (shown: String, plain: String)? {
    guard var value = figure.decimal else { return scientific(figure.near) }
    if let places {
      value = value.rounded(.plain, places: places)
    } else if figure.exact == nil || -value.exponent > Self.mostExactPlaces {
      value = value.rounded(.plain, places: Self.mostFigures - 1 - value.order)
    }
    if value.exponent > 0 && value.order >= Self.widest || value.order < -9 && !value.isZero {
      let rounded = value.rounded(.plain, places: Self.mostFigures - 1 - value.order)
      // Rounding can carry into a new figure in front.
      let order = rounded.order
      let digits = rounded.significand.description.trimmedZeros
      let fraction = digits.dropFirst()
      let text =
        (value.sign == .minus ? "-" : "") + digits.prefix(1)
        + (fraction.isEmpty ? "" : "\(point)\(fraction)") + "e\(order)"
      return (text, text)
    }
    let text = NSDecimalNumber(decimal: value).description(withLocale: Figure.plain)
    let parts = text.split(separator: ".", maxSplits: 1)
    var whole = String(parts.first ?? "0")
    let sign = whole.hasPrefix("-") ? "-" : ""
    whole.removeFirst(sign.count)
    var fraction = parts.count > 1 ? String(parts[1]) : ""
    if let places, places > 0 {
      fraction += String(repeating: "0", count: max(0, places - fraction.count))
    }
    let end = fraction.isEmpty ? "" : "\(point)\(fraction)"
    var grouped = ""
    for (index, digit) in whole.enumerated() {
      if index > 0, whole.count >= Self.leastGrouped, (whole.count - index).isMultiple(of: 3) {
        grouped.append(group)
      }
      grouped.append(digit)
    }
    return (sign + grouped + end, sign + whole + end)
  }

  /// A number that only a `Double` can hold, with the figures that it has for sure.
  private func scientific(_ value: Double) -> (shown: String, plain: String)? {
    guard value.isFinite else { return nil }
    let parts = value.magnitude.description.split(separator: "e")
    guard parts.count == 2, var order = Int(parts[1]),
      let mantissa = Decimal(string: String(parts[0]), locale: Figure.plain)
    else { return nil }
    var carried = mantissa.rounded(.plain, places: Self.mostFigures - 1)
    // Rounding can carry into a new figure in front.
    if carried >= 10 {
      carried = carried.rounded(.plain, places: Self.mostFigures - 2) / 10
      order += 1
    }
    let rounded = carried.description
    let digits = rounded.contains(".") ? rounded.trimmingSuffix("0") : rounded[...]
    let plain = digits.trimmingSuffix(".")
    let text = (value < 0 ? "-" : "") + plain
    return (text.replacing(".", with: String(point)) + "e\(order)", text + "e\(order)")
  }

  /// Reads figures with separators. A single one is the decimal point, unless it can only be a group here.
  func read(_ text: String) -> Decimal? {
    let signs = text.filter { $0 == "." || $0 == "," }
    var point: Character?
    if let last = signs.last {
      if Set(signs).count == 2 {
        guard signs.filter({ $0 == last }).count == 1 else { return nil }
        point = last
      } else if signs.count == 1 {
        let behind = text.split(separator: last, omittingEmptySubsequences: false).last ?? ""
        let ahead = text.prefix { $0 != last }
        let isGroup = last == group && behind.count == 3 && 1...3 ~= ahead.count && ahead != "0"
        point = isGroup ? nil : last
      }
    }
    let parts =
      point.map { text.split(separator: $0, omittingEmptySubsequences: false) } ?? [text[...]]
    let groups = parts[0].split(omittingEmptySubsequences: false) { $0 == "." || $0 == "," }
    if groups.count > 1 {
      guard 1...3 ~= groups[0].count, groups.dropFirst().allSatisfy({ $0.count == 3 }) else {
        return nil
      }
    }
    let whole = groups.joined()
    return Decimal(
      string: (whole.isEmpty ? "0" : whole) + "." + (parts.count > 1 ? parts[1] + "0" : "0"),
      locale: Figure.plain)
  }
}

extension StringProtocol {
  fileprivate func trimmingSuffix(_ suffix: Character) -> SubSequence {
    var result = self[...]
    while result.last == suffix { result = result.dropLast() }
    return result
  }
}

extension String {
  fileprivate var trimmedZeros: String {
    var result = self
    while result.count > 1, result.hasSuffix("0") { result.removeLast() }
    return result
  }
}
