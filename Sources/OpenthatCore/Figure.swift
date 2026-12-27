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

  init?(_ value: Double) {
    guard value.isFinite else { return nil }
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

  private func combine(
    _ other: Figure, _ exactly: (Decimal, Decimal) -> Decimal, _ nearly: (Double, Double) -> Double
  ) -> Figure? {
    if let exact, let other = other.exact {
      let result = exactly(exact, other)
      if !result.isNaN { return Figure(result) }
    }
    return Figure(nearly(near, other.near))
  }

  func adding(_ other: Figure) -> Figure? { combine(other, +, +) }
  func subtracting(_ other: Figure) -> Figure? { combine(other, -, -) }
  func multiplied(by other: Figure) -> Figure? { combine(other, *, *) }
  func divided(by other: Figure) -> Figure? { other.isZero ? nil : combine(other, /, /) }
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
    if let exact, let count = other.whole, count.magnitude <= 1000 {
      var result = Decimal(1)
      for _ in 0..<count.magnitude {
        result *= exact
        if result.isNaN { break }
      }
      if !result.isNaN {
        guard count < 0 else { return Figure(result) }
        return result.isZero ? nil : Figure(1 / result)
      }
    }
    return Figure(pow(near, other.near))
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
    guard var value = figure.decimal else { return nil }
    if let places {
      value = value.rounded(.plain, places: places)
    } else if figure.exact == nil || -value.exponent > Self.mostExactPlaces {
      value = value.rounded(.plain, places: Self.mostFigures - 1 - value.order)
    }
    if value.exponent > 0 && value.order >= Self.widest || value.order < -9 && !value.isZero {
      let order = value.order
      let digits = value.rounded(.plain, places: Self.mostFigures - 1 - order).significand
        .description.trimmedZeros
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

extension String {
  fileprivate var trimmedZeros: String {
    var result = self
    while result.count > 1, result.hasSuffix("0") { result.removeLast() }
    return result
  }
}
