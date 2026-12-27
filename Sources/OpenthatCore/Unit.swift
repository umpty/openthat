import Foundation

/// A unit of measurement or a currency.
struct Unit: Equatable, Sendable {
  enum Dimension: Equatable, Sendable {
    case length, area, volume, mass, temperature, time, speed, data, dataRate, energy, power,
      pressure, angle, consumption, currency
  }

  let symbol: String
  let dimension: Dimension
  let factor: Decimal
  var offset = Decimal(0)
  /// Whether more of it is less of the base, such as miles for each gallon.
  var isReciprocal = false

  func base(_ value: Figure) -> Figure? {
    if isReciprocal { return Figure(factor).divided(by: value) }
    return value.multiplied(by: Figure(factor))?.adding(Figure(offset))
  }

  func value(ofBase base: Figure) -> Figure? {
    if isReciprocal { return Figure(factor).divided(by: base) }
    return base.subtracting(Figure(offset))?.divided(by: Figure(factor))
  }

  func convert(_ value: Figure, to other: Unit) -> Figure? {
    guard dimension == other.dimension else { return nil }
    return self == other ? value : base(value).flatMap(other.value(ofBase:))
  }
}

enum Units {
  /// The symbol that is shown, the factor to the base, and every other spelling.
  private static let table: [(Unit.Dimension, [(String, String, String)])] = [
    (
      .length,
      [
        ("mm", "0.001", "millimeter millimeters millimetre millimetres"),
        ("cm", "0.01", "centimeter centimeters centimetre centimetres"),
        ("dm", "0.1", "decimeter decimeters decimetre decimetres"),
        ("m", "1", "meter meters metre metres"),
        ("km", "1000", "kilometer kilometers kilometre kilometres kms"),
        ("µm", "0.000001", "um micron microns micrometer micrometers micrometre micrometres"),
        ("nm", "0.000000001", "nanometer nanometers nanometre nanometres"),
        ("in", "0.0254", "inch inches \" ″"),
        ("ft", "0.3048", "foot feet ' ′"),
        ("yd", "0.9144", "yard yards"),
        ("mi", "1609.344", "mile miles"),
        ("nmi", "1852", "nautical_mile nautical_miles"),
        ("ly", "9460730472580800", "lightyear lightyears light_year light_years"),
        ("au", "149597870700", "astronomical_unit astronomical_units"),
      ]
    ),
    (
      .area,
      [
        ("mm²", "0.000001", "mm2 mm^2 sq_mm"),
        ("cm²", "0.0001", "cm2 cm^2 sq_cm"),
        ("m²", "1", "m2 m^2 sqm sq_m square_meter square_meters square_metre square_metres"),
        ("km²", "1000000", "km2 km^2 sq_km square_kilometer square_kilometers square_kilometres"),
        ("ha", "10000", "hectare hectares"),
        ("in²", "0.00064516", "in2 in^2 sqin sq_in square_inch square_inches"),
        ("ft²", "0.09290304", "ft2 ft^2 sqft sq_ft square_foot square_feet"),
        ("yd²", "0.83612736", "yd2 yd^2 sq_yd square_yard square_yards"),
        ("mi²", "2589988.110336", "mi2 mi^2 sq_mi square_mile square_miles"),
        ("acres", "4046.8564224", "acre"),
      ]
    ),
    (
      .volume,
      [
        ("ml", "0.001", "milliliter milliliters millilitre millilitres cc cm³ cm3 cm^3"),
        ("cl", "0.01", "centiliter centiliters centilitre centilitres"),
        ("dl", "0.1", "deciliter deciliters decilitre decilitres"),
        ("l", "1", "liter liters litre litres dm³ dm3 dm^3"),
        ("m³", "1000", "m3 m^3 cubic_meter cubic_meters cubic_metre cubic_metres"),
        ("tsp", "0.00492892159375", "teaspoon teaspoons"),
        ("tbsp", "0.01478676478125", "tablespoon tablespoons"),
        ("fl oz", "0.0295735295625", "fl_oz floz fluid_ounce fluid_ounces"),
        ("cups", "0.2365882365", "cup"),
        ("pt", "0.473176473", "pint pints"),
        ("qt", "0.946352946", "quart quarts"),
        ("gal", "3.785411784", "gallon gallons us_gal us_gallon us_gallons"),
        ("imp gal", "4.54609", "imp_gal imperial_gallon imperial_gallons uk_gallon uk_gallons"),
        ("imp pt", "0.56826125", "imp_pt imperial_pint imperial_pints uk_pint uk_pints"),
        ("in³", "0.016387064", "in3 in^3 cubic_inch cubic_inches"),
        ("ft³", "28.316846592", "ft3 ft^3 cubic_foot cubic_feet"),
      ]
    ),
    (
      .mass,
      [
        ("mg", "0.001", "milligram milligrams"),
        ("g", "1", "gram grams"),
        ("kg", "1000", "kilogram kilograms kilo kilos kgs"),
        ("t", "1000000", "ton tons tonne tonnes metric_ton metric_tons"),
        ("µg", "0.000001", "ug microgram micrograms"),
        ("oz", "28.349523125", "ounce ounces"),
        ("lb", "453.59237", "lbs pound pounds"),
        ("st", "6350.29318", "stone stones"),
        ("short tons", "907184.74", "short_ton us_ton us_tons"),
        ("long tons", "1016046.9088", "long_ton"),
        ("ct", "0.2", "carat carats"),
      ]
    ),
    (
      .time,
      [
        ("ns", "0.000000001", "nanosecond nanoseconds"),
        ("µs", "0.000001", "us microsecond microseconds"),
        ("ms", "0.001", "millisecond milliseconds"),
        ("s", "1", "sec secs second seconds"),
        ("min", "60", "mins minute minutes"),
        ("h", "3600", "hr hrs hour hours"),
        ("days", "86400", "d day"),
        ("weeks", "604800", "wk week"),
        ("months", "2629746", "month"),
        ("years", "31556952", "yr yrs year"),
      ]
    ),
    (
      .speed,
      [
        ("m/s", "3.6", "mps"),
        ("km/h", "1", "kmh kph kmph"),
        ("mph", "1.609344", "mi/h"),
        ("kn", "1.852", "knot knots kt kts"),
        ("ft/s", "1.09728", "fps"),
      ]
    ),
    (
      .data,
      [
        ("bit", "1", "bits"), ("kbit", "1000", "kilobit kilobits"),
        ("Mbit", "1000000", "megabit megabits"), ("Gbit", "1000000000", "gigabit gigabits"),
        ("B", "8", "byte bytes"), ("kB", "8000", "kilobyte kilobytes"),
        ("MB", "8000000", "megabyte megabytes"), ("GB", "8000000000", "gigabyte gigabytes"),
        ("TB", "8000000000000", "terabyte terabytes"),
        ("PB", "8000000000000000", "petabyte petabytes"),
        ("KiB", "8192", "kibibyte kibibytes"), ("MiB", "8388608", "mebibyte mebibytes"),
        ("GiB", "8589934592", "gibibyte gibibytes"), ("TiB", "8796093022208", "tebibyte tebibytes"),
      ]
    ),
    (
      .dataRate,
      [
        ("kbit/s", "0.001", "kbps"), ("Mbit/s", "1", "mbps"), ("Gbit/s", "1000", "gbps"),
        ("kB/s", "0.008", ""), ("MB/s", "8", ""), ("GB/s", "8000", ""), ("MiB/s", "8.388608", ""),
      ]
    ),
    (
      .energy,
      [
        ("J", "1", "joule joules"), ("kJ", "1000", "kilojoule kilojoules"),
        ("MJ", "1000000", "megajoule megajoules"),
        ("Wh", "3600", "watt_hour watt_hours"), ("kWh", "3600000", "kilowatt_hour kilowatt_hours"),
        ("MWh", "3600000000", "megawatt_hour megawatt_hours"),
        ("cal", "4.184", "calorie calories"), ("kcal", "4184", "kilocalorie kilocalories"),
        ("BTU", "1055.05585262", "btus"),
      ]
    ),
    (
      .power,
      [
        ("W", "1", "watt watts"), ("kW", "1000", "kilowatt kilowatts"),
        ("MW", "1000000", "megawatt megawatts"), ("mW", "0.001", "milliwatt milliwatts"),
        ("hp", "745.69987158227022", "horsepower"), ("PS", "735.49875", "pk metric_horsepower"),
      ]
    ),
    (
      .pressure,
      [
        ("Pa", "1", "pascal pascals"), ("hPa", "100", "mbar millibar"),
        ("kPa", "1000", "kilopascal"),
        ("MPa", "1000000", "megapascal"), ("bar", "100000", "bars"),
        ("psi", "6894.757293168361", ""), ("atm", "101325", "atmosphere atmospheres"),
        ("mmHg", "133.322387415", "torr"),
      ]
    ),
    (
      .angle,
      [
        ("°", "1", "deg degree degrees"),
        ("rad", "57.295779513082320876798154814105170332", "radian radians"),
        ("turns", "360", "turn"), ("grad", "0.9", "gon"),
      ]
    ),
  ]

  private static let special: [(Unit, String)] = [
    (Unit(symbol: "°C", dimension: .temperature, factor: 1), "c celsius degc deg_c"),
    (
      Unit(
        symbol: "°F", dimension: .temperature, factor: Decimal(5) / 9, offset: Decimal(-160) / 9),
      "f fahrenheit degf deg_f"
    ),
    (
      Unit(symbol: "K", dimension: .temperature, factor: 1, offset: -decimal("273.15")),
      "kelvin kelvins"
    ),
    (Unit(symbol: "l/100 km", dimension: .consumption, factor: 1), "l/100km l/100 litres/100km"),
    (
      Unit(symbol: "km/l", dimension: .consumption, factor: 100, isReciprocal: true),
      "kmpl km_per_l"
    ),
    (
      Unit(
        symbol: "mpg", dimension: .consumption, factor: decimal("235.214583333333333"),
        isReciprocal: true), "us_mpg mpg_us"
    ),
    (
      Unit(
        symbol: "imp mpg", dimension: .consumption, factor: decimal("282.480936331822"),
        isReciprocal: true), "imp_mpg uk_mpg mpg_imp"
    ),
  ]

  private static func decimal(_ text: String) -> Decimal {
    Decimal(string: text, locale: Figure.plain) ?? .nan
  }

  /// Every spelling. The first of two that only differ in capitals is found in either.
  static let bySpelling: [String: Unit] = {
    var exact: [String: Unit] = [:]
    var loose: [String: Unit] = [:]
    func add(_ unit: Unit, _ others: String) {
      let spellings =
        [unit.symbol]
        + others.split(separator: " ").map { $0.replacingOccurrences(of: "_", with: " ") }
      for spelling in spellings {
        exact[spelling] = exact[spelling] ?? unit
        loose[spelling.lowercased()] = loose[spelling.lowercased()] ?? unit
      }
    }
    for (dimension, units) in table {
      for (symbol, factor, others) in units {
        add(Unit(symbol: symbol, dimension: dimension, factor: decimal(factor)), others)
      }
    }
    for (unit, others) in special { add(unit, others) }
    // Small letters mean the unit that people ask for.
    for (spelling, symbol) in [
      ("mb", "MB"), ("gb", "GB"), ("kb", "kB"), ("KB", "kB"), ("tb", "TB"), ("mw", "MW"),
      ("mb/s", "MB/s"),
    ] {
      loose[spelling] = exact[symbol]
    }
    return exact.merging(loose) { exact, _ in exact }
  }()

  static let longestSpelling = bySpelling.keys.map(\.count).max() ?? 0

  static func named(_ spelling: String) -> Unit? {
    bySpelling[spelling] ?? bySpelling[spelling.lowercased()]
  }

  /// What a measure without a wish is turned into.
  static func counterpart(of unit: Unit, prefersMetric: Bool) -> Unit? {
    let toMetric = [
      "in": "cm", "ft": "m", "yd": "m", "mi": "km", "nmi": "km", "lb": "kg", "oz": "g", "st": "kg",
      "°F": "°C", "gal": "l", "imp gal": "l", "pt": "l", "imp pt": "l", "qt": "l", "fl oz": "ml",
      "cups": "ml", "mph": "km/h", "kn": "km/h", "acres": "ha", "ft²": "m²", "yd²": "m²",
      "mi²": "km²", "in²": "cm²", "mpg": "l/100 km", "imp mpg": "l/100 km", "psi": "bar",
      "hp": "kW", "PS": "kW", "short tons": "t", "long tons": "t", "BTU": "kJ",
    ]
    let toOther = [
      "mm": "in", "cm": "in", "m": "ft", "km": "mi", "g": "oz", "kg": "lb", "°C": "°F", "l": "gal",
      "ml": "fl oz", "km/h": "mph", "ha": "acres", "m²": "ft²", "km²": "mi²", "bar": "psi",
      "l/100 km": "mpg", "kW": "hp",
    ]
    if let symbol = toMetric[unit.symbol] { return bySpelling[symbol] }
    return prefersMetric ? nil : toOther[unit.symbol].flatMap { bySpelling[$0] }
  }

  static let currencySigns: [Character: String] = [
    "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR", "₩": "KRW", "₺": "TRY", "₱": "PHP",
    "฿": "THB", "₪": "ILS",
  ]

  static let currencyNames: [String: String] = [
    "euro": "EUR", "euros": "EUR", "dollar": "USD", "dollars": "USD", "yen": "JPY", "yuan": "CNY",
    "renminbi": "CNY", "rmb": "CNY", "rupee": "INR", "rupees": "INR", "franc": "CHF",
    "francs": "CHF", "zloty": "PLN", "złoty": "PLN", "won": "KRW", "krona": "SEK",
    "sterling": "GBP",
    "rand": "ZAR", "forint": "HUF", "lira": "TRY", "shekel": "ILS", "shekels": "ILS",
    "baht": "THB", "kč": "CZK", "zł": "PLN", "ringgit": "MYR", "peso": "MXN", "pesos": "MXN",
  ]
}
