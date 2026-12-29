import Foundation
import Testing

@testable import OpenthatCore

private let american = Locale(identifier: "en_US")
private let dutch = Locale(identifier: "nl_NL")

let rates = Rates(
  day: DateComponents(year: 2026, month: 12, day: 24),
  perEuro: ["USD": 1.25, "GBP": 0.8, "JPY": 160, "CAD": 1.5])

private func answer(_ text: String, _ locale: Locale = american, _ rates: Rates? = rates)
  -> String?
{
  guard case .answer(let answer) = Calculator(locale: locale, rates: rates).outcome(of: text) else {
    return nil
  }
  return answer.text
}

struct CalculatorTests {
  @Test(arguments: [
    ("sin(1)^2+cos(1)^2", "1"), ("ln(10)^2", "5.30189811048"), ("log(1000)^2", "9"),
    ("log2(8)^2", "9"), ("round(2.6)^2", "9"), ("floor(2.5)^2", "4"), ("ceil(2.1)^2", "9"),
    ("exp(1)^2", "7.38905609893"), ("sqrt(9)!", "6"), ("cos(60 deg)^2", "0.25"),
    ("sin(1)^2", "0.708073418274"), ("2*ln(3)^2", "2.41389792163"), ("abs(-3)^3", "27"),
    ("sqrt(16)^2", "16"), ("√(16)^2", "16"), ("sqrt 9^2", "9"), ("√(9)!", "6"), ("√(4)^3", "8"),
    ("sin(30)°", "0.5"), ("sin(30) deg", "0.5"), ("cos(60)°", "0.5"), ("tan(45) deg", "1"),
    ("sin(pi/2) rad", "1"), ("2*sin(30)°", "1"),
  ])
  func takes_only_the_bracket_as_the_argument(_ text: String, _ expected: String) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    ("1e-70*1e-70", "1e-140"), ("0.1^200", "1e-200"), ("0.001^50", "1e-150"),
    ("1e200/1e100", "1e100"), ("2^-100", "7.88860905221e-31"), ("10^150", "1e150"),
    ("2^-600", "2.4099198651e-181"), ("1e-300*1e-300", nil), ("1e200*1e200", nil),
    ("4.542*7.15e-97", "3.24753e-96"), ("tan(54e-35)^2", "2.916e-67"),
    ("1/139998698896.000000000240961616", "7.14292352633e-12"),
    ("1/1159740456.000000000271632940", "8.62261892156e-10"),
    ("99999999999999e90*1", "1e104"), ("99999999999999e80*1", "1e94"),
    ("0.99999999999999e-20*1", "1e-20"),
    ("99999999999999e-290*1", "1e-276"), ("-99999999999999e90*1", "-1e104"),
    ("round(12345678901234567)", "12,345,678,901,234,567"),
    ("abs(-9007199254740993)", "9,007,199,254,740,993"),
    ("floor(12345678901234567.5)", "12,345,678,901,234,567"),
    ("ceil(12345678901234567.5)", "12,345,678,901,234,568"),
  ])
  func never_turns_a_number_around_when_it_is_too_small_or_large(
    _ text: String, _ expected: String?
  ) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    ("577-185-157", "235"), ("10-4-3", "3"), ("100/10/2", "5"), ("20-5-2", "13"), ("9/3/3", "1"),
    ("100-10-1", "89"), ("1/2/4", "0.125"), ("45-12-3", "30"), ("1000/12", "83.3333333333"),
    ("1000/12/2", "41.6666666667"), ("2024-1998", "26"), ("1500-1234", "266"),
    ("12000/12", "1000"), ("1899/12", "158.25"), ("2101/12", "175.083333333"),
  ])
  func three_numbers_with_a_minus_or_a_slash_are_a_sum(_ text: String, _ expected: String) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    "2026-12-31", "31-12-2026", "12/31/2026", "31/12/2026", "2026/12/31", "10-04-03", "5-7-2026",
    "555-1234", "1-800-555-1234", "555-123-4567", "978-3-16-148410-0", "2026-12", "12/2026",
    "+31-20-123", "0800-1234-567", "020 7946 0958",
  ])
  func a_date_or_a_telephone_number_is_no_sum(_ text: String) {
    #expect(answer(text) == nil, "\(text)")
  }

  @Test(arguments: [
    ("1+1", "2"), ("0.1+0.2", "0.3"), ("2+3*4", "14"), ("(2+3)*4", "20"), ("-2^2", "-4"),
    ("2^3^2", "512"), ("2**10", "1024"), ("7/2", "3.5"), ("1/3", "0.333333333333"),
    ("2/3", "0.666666666667"), ("12 x 12", "144"), ("6 × 7 ÷ 2", "21"), ("5!", "120"),
    ("17 mod 5", "2"), ("17 % 5", "2"), ("-7 mod 3", "2"), ("2(3+4)", "14"),
    ("2pi", "6.28318530718"),
    ("sqrt 16", "4"), ("sqrt(2)", "1.41421356237"), ("√9+1", "4"), ("sin(30°)", "0.5"),
    ("sin(pi)", "0"), ("cos 60 deg", "0.5"), ("ln(e)", "1"), ("log 1000", "3"),
    ("200+10%", "220"), ("200-10%", "180"), ("200*10%", "20"), ("15% of 80", "12"),
    ("25% off 80", "60"), ("10%+5%", "0.15"), ("1e3+1", "1001"),
    ("2^64", "18,446,744,073,709,551,616"),
    ("1,234.5*2", "2469"), ("1.234,5*2", "2469"), ("1,234+1", "1235"), ("1,5*2", "3"),
    ("5k*2", "10,000"), ("1.5M/2", "750,000"), ("255 in hex", "0xFF"), ("0xff+1", "256"),
    ("10 to binary", "0b1010"), ("(1+2", "3"), ("3+4=", "7"), ("1/1000000000000", "1e-12"),
    ("2^200", "1.60693804426e60"), ("1234567.891+0", "1,234,567.891"), (".5+.5", "1"),
  ])
  func calculates(_ text: String, _ expected: String) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    ("249 usd in eur", "199.20 EUR"), ("$20 in eur", "16.00 EUR"), ("20 eur to $", "25.00 USD"),
    ("€20", "25.00 USD"), ("10 dollars in pounds", nil), ("10 dollars in gbp", "6.40 GBP"),
    ("£8 as jpy", "1600.00 JPY"), ("100 eur + 25 usd in gbp", "96.00 GBP"),
    ("$100 + 21%", "121.00 USD"), ("3 * €4.50 in eur", "13.50 EUR"), ("1 jpy in gbp", "0.0050 GBP"),
    ("100 usd / 4", "25.00 USD"), ("20% of 50 eur", "10.00 EUR"), ("5 chf in eur", nil),
  ])
  func converts_money(_ text: String, _ expected: String?) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    ("5 ft 11 in to cm", "180.34 cm"), ("5 ft 11 in cm", "180.34 cm"),
    ("5'11\" in cm", "180.34 cm"),
    ("5 ft 11 in in cm", "180.34 cm"), ("10 in in cm", "25.4 cm"), ("72 kg in lb", "158.733 lb"),
    ("100 km to miles", "62.1371 mi"), ("100 f in c", "37.7778 °C"), ("212°F in °C", "100 °C"),
    ("0 kelvin in c", "-273.15 °C"), ("37 celsius in fahrenheit", "98.6 °F"),
    ("1h 30min in s", "5400 s"), ("1h30 in min", "90 min"), ("90 min in hours", "1.5 h"),
    ("30 mpg in l/100km", "7.84049 l/100 km"), ("5 l/100km in mpg", "47.0429 mpg"),
    ("1 GB in MB", "1000 MB"), ("1 GiB in MB", "1073.74 MB"), ("100 Mbit/s in MB/s", "12.5 MB/s"),
    ("3 km + 200 m", "3.2 km"), ("2 * 3 kg", "6 kg"), ("5 km / 2", "2.5 km"),
    ("10 km / 500 m", "20"), ("1 sq ft in m2", "0.092903 m²"), ("2 fl oz in ml", "59.1471 ml"),
    ("180° in rad", "3.14159 rad"), ("1234567 km in m", "1,234,567,000 m"),
    ("100 km/h in mph", "62.1371 mph"), ("6 ft", "1.8288 m"), ("5 kg", "11.0231 lb"),
    ("(2+3) km in m", "5000 m"),
  ])
  func converts_measures(_ text: String, _ expected: String) {
    #expect(answer(text) == expected, "\(text)")
  }

  @Test(arguments: [
    "", "5", "calendar", "1password", "2024", "pi", "2026-12-28", "12/11/2026", "020-1234567",
    "+31 6 12345678", "192.168.1.1", "1.2.3", "5 kg in m", "5 kg + 2 m", "5 km + 2", "1/0",
    "5 mod 0", "20 c + 3 c", "3 kg * 2 kg", "log(-1)", "sqrt(-1)", "tan(90°)", "(1+2))", "1+", "*3",
    "171!", "2.5!", "hello 5", "5 of 3", "report 2026.pdf", "3 days", "in 5", "sqrt(16) km",
    "ln(2) kg", "sin(30) kg", "sin(30)°C", "0^-1", "10^400",
    "2.5 in hex", "7-zip", "mp3", "h264", "1 e", "a5 in b5",
  ])
  func leaves_other_text_alone(_ text: String) {
    #expect(answer(text) == nil, "\(text)")
  }

  @Test func writes_numbers_as_the_mac_does() {
    #expect(answer("1.234,5*2", dutch) == "2469")
    #expect(answer("1.234+1", dutch) == "1235")
    #expect(answer("7/2", dutch) == "3,5")
    #expect(answer("5 kg", dutch) == nil)
    #expect(answer("6 ft", dutch) == "1,8288 m")
    #expect(answer("$20", dutch) == "16,00 EUR")
    #expect(answer("$15 in eur", Locale(identifier: "en_CA")) == "10.00 EUR")
  }

  @Test func copies_a_number_that_other_programs_read() throws {
    let outcome = Calculator(locale: american, rates: rates).outcome(of: "10000 eur in usd")
    guard case .answer(let answer) = outcome else {
      Issue.record("no answer")
      return
    }
    #expect(answer.text == "12,500.00 USD" && answer.copy == "12500.00")
    #expect(answer.day == DateComponents(year: 2026, month: 12, day: 24))
  }

  @Test func asks_for_rates_only_for_money() {
    let calculator = Calculator(locale: american, rates: nil)
    #expect(calculator.outcome(of: "249 usd in eur") == .needsRates)
    #expect(calculator.outcome(of: "249 usd in kg") == nil)
    #expect(calculator.outcome(of: "usd") == nil)
    #expect(answer("5 ft in cm", american, nil) == "152.4 cm")
  }

  @Test func does_not_read_a_text_without_end() {
    #expect(answer(String(repeating: "1", count: 30) + "+1") != nil)
    #expect(answer(String(repeating: "1", count: Calculator.longest) + "+1") == nil)
  }

  @Test func survives_anything_that_is_typed() {
    let pieces = [
      "1", "2.5", "1e99", "0x", "(", ")", "-", "^", "!", "%", "in", "km", "usd", "$", "sqrt", " ",
      ",",
      ".", "e", "pi", "of", "°", "'", "é", "日", "\u{0}", "mod", "/", "0b1", "m2", "=", "->",
    ]
    var random = Seeded(state: 7)
    let calculator = Calculator(locale: american, rates: rates)
    for _ in 0..<20_000 {
      let text = (0..<Int.random(in: 1...9, using: &random)).map { _ in
        pieces.randomElement(using: &random) ?? ""
      }.joined()
      _ = calculator.outcome(of: text)
    }
    _ = calculator.outcome(of: String(repeating: "(", count: 5000) + "1")
    _ = calculator.outcome(of: "1" + String(repeating: "-", count: 150) + "1")
    _ = calculator.outcome(of: "9e99^999")
  }
}

struct Seeded: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9e37_79b9_7f4a_7c15
    var value = state
    value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
    value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
    return value ^ (value >> 31)
  }
}

struct RatesTests {
  private func file(_ cubes: String) -> Data {
    Data(
      """
      <?xml version="1.0" encoding="UTF-8"?>
      <gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" \
      xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref"><Cube>\(cubes)</Cube></gesmes:Envelope>
      """.utf8)
  }

  @Test func reads_the_file_of_the_bank() throws {
    let rates = try #require(
      Rates(
        xml: file(
          "<Cube time='2026-12-24'><Cube currency='USD' rate='1.0950'/><Cube currency='JPY' rate='163.2'/></Cube>"
        )))
    #expect(rates.day == DateComponents(year: 2026, month: 12, day: 24))
    #expect(rates.perEuro == ["EUR": 1, "USD": 1.095, "JPY": 163.2])
    let copy = try JSONDecoder().decode(Rates.self, from: JSONEncoder().encode(rates))
    #expect(copy == rates)
  }

  @Test(arguments: [
    "", "<Cube time='2026-12-24'></Cube>", "<Cube currency='USD' rate='1.1'/>",
    "<Cube time='2026-12-24'><Cube currency='USD' rate='-1'/></Cube>",
    "<Cube time='2026-12-24'><Cube currency='USD' rate='0'/></Cube>",
    "<Cube time='2026-12-24'><Cube currency='usd' rate='1'/></Cube>",
    "<Cube time='2026-12-24'><Cube currency='USD' rate='1'/><Cube currency='USD' rate='2'/></Cube>",
    "<Cube time='2026-13-24'><Cube currency='USD' rate='1'/></Cube>",
    "<Cube time='today'><Cube currency='USD' rate='1'/></Cube>",
  ])
  func refuses_a_file_that_is_not_right(_ cubes: String) {
    #expect(Rates(xml: file(cubes)) == nil)
  }

  @Test func refuses_stored_rates_that_were_changed() {
    let text = #"{"day":{"year":2026,"month":12,"day":24},"perEuro":{"USD":-1}}"#
    #expect(throws: (any Error).self) {
      try JSONDecoder().decode(Rates.self, from: Data(text.utf8))
    }
  }
}
