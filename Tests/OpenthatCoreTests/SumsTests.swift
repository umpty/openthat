import Foundation
import Testing

@testable import OpenthatCore

/// Sums made by `tools/sums.py` with what Python says about each of them.
struct SumsTests {
  private struct Sum {
    let isExact: Bool
    let text: String
    let expected: Double
    let magnitude: Double
  }

  private static func sums() throws -> [Sum] {
    let path =
      ProcessInfo.processInfo.environment["OPENTHAT_SUMS"]
      ?? URL(filePath: #filePath).deletingLastPathComponent().appending(path: "sums.tsv").path
    let lines = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n")
    return lines.compactMap { line in
      let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard fields.count == 4, let magnitude = Double(fields[3]) else { return nil }
      var expected = Double(fields[2])
      if expected == nil {
        let parts = fields[2].split(separator: "/")
        if parts.count == 2, let top = Double(parts[0]), let bottom = Double(parts[1]) {
          expected = top / bottom
        }
      }
      guard let expected else { return nil }
      return Sum(
        isExact: fields[0] == "exact", text: String(fields[1]), expected: expected,
        magnitude: magnitude)
    }
  }

  private func isRight(_ sum: Sum, _ got: Double) -> Bool {
    if sum.isExact {
      return sum.expected == 0
        ? got == 0 : abs(got - sum.expected) <= abs(sum.expected) * 6e-12
    }
    return abs(got - sum.expected) <= 1e-9 * sum.magnitude + 1e-300
      || abs(got - sum.expected) <= abs(sum.expected) * 1e-9
  }

  @Test func never_shows_a_wrong_answer_for_thousands_of_sums() throws {
    let calculator = Calculator(locale: Locale(identifier: "en_US"), rates: nil)
    var wrong: [String] = []
    var silent: [String] = []
    let all = try Self.sums()
    #expect(all.count > 2000)
    for sum in all {
      guard case .answer(let answer)? = calculator.outcome(of: sum.text) else {
        if sum.isExact { silent.append(sum.text) }
        continue
      }
      guard let got = Double(answer.copy), isRight(sum, got) else {
        wrong.append("\(sum.text) = \(answer.copy), not \(sum.expected)")
        continue
      }
    }
    #expect(wrong.isEmpty, "\(wrong.count) wrong, for example \(wrong.prefix(12))")
    #expect(
      silent.count * 100 <= all.count,
      "\(silent.count) plain sums without answer: \(silent.prefix(8))"
    )
  }
}
