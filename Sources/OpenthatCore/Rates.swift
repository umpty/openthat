package import Foundation

/// What one euro was worth on a day, as the European Central Bank publishes it.
package struct Rates: Codable, Equatable, Sendable {
  package static let source = "ecb.europa.eu"
  package static let address = "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml"
  package static let mostBytes = 200_000
  private static let mostCurrencies = 200

  /// The day of the bank, as year, month and day.
  package let day: DateComponents
  let perEuro: [String: Decimal]

  package init?(day: DateComponents, perEuro: [String: Decimal]) {
    let isRight = perEuro.allSatisfy { code, rate in
      code.utf8.count == 3 && code.utf8.allSatisfy { 65...90 ~= $0 } && rate > 0 && !rate.isNaN
    }
    guard isRight, !perEuro.isEmpty, perEuro.count <= Self.mostCurrencies, day.year != nil,
      1...12 ~= day.month ?? 0, 1...31 ~= day.day ?? 0
    else { return nil }
    self.day = day
    self.perEuro = perEuro.merging(["EUR": 1]) { $1 }
  }

  /// Reads the file of the bank. Anything unexpected in it means no rates at all.
  package init?(xml: Data) {
    guard xml.count <= Self.mostBytes else { return nil }
    let reader = Reader()
    let parser = XMLParser(data: xml)
    parser.shouldResolveExternalEntities = false
    // SAFETY: the reader outlives the parser, which is only used here.
    unsafe parser.delegate = reader
    guard withExtendedLifetime(reader, { parser.parse() }), !reader.isWrong, let day = reader.day
    else { return nil }
    self.init(day: day, perEuro: reader.rates)
  }

  package init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    guard
      let rates = Rates(
        day: try values.decode(DateComponents.self, forKey: .day),
        perEuro: try values.decode([String: Decimal].self, forKey: .perEuro))
    else {
      throw DecodingError.dataCorruptedError(
        forKey: .perEuro, in: values, debugDescription: "no rates")
    }
    self = rates
  }

  func unit(_ code: String) -> Unit? {
    perEuro[code].map { Unit(symbol: code, dimension: .currency, factor: 1 / $0) }
  }

  private final class Reader: NSObject, XMLParserDelegate {
    var day: DateComponents?
    var rates: [String: Decimal] = [:]
    var isWrong = false

    func parser(
      _ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
      qualifiedName: String?, attributes: [String: String]
    ) {
      guard element == "Cube" else { return }
      if let time = attributes["time"] {
        let parts = time.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, day == nil else {
          isWrong = true
          return
        }
        day = DateComponents(year: parts[0], month: parts[1], day: parts[2])
      }
      if let code = attributes["currency"] {
        guard let text = attributes["rate"], text.allSatisfy({ $0.isNumber || $0 == "." }),
          let rate = Decimal(string: text, locale: Figure.plain), rates[code] == nil
        else {
          isWrong = true
          return
        }
        rates[code] = rate
      }
    }
  }
}
