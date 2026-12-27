import Foundation
package import Observation
package import OpenthatCore

/// The exchange rates. There are none, and nothing is asked for, until the user wants them.
@Observable
package final class Money {
  private nonisolated struct Kept: Codable, Sendable {
    let rates: Rates
    let fetched: Date
  }

  /// The bank publishes once a day.
  private static let freshness: TimeInterval = 12 * 3600
  private static let pause: TimeInterval = 600

  package private(set) var rates: Rates?
  package private(set) var isFetching = false
  package private(set) var hasFailed = false
  @ObservationIgnored package var changed: () -> Void = {}
  @ObservationIgnored private var fetched = Date.distantPast
  @ObservationIgnored private var tried = Date.distantPast
  @ObservationIgnored private let source: any RatesSource
  @ObservationIgnored private let document: Document<Kept>
  @ObservationIgnored private let now: () -> Date

  package init(around: Surroundings) {
    source = around.rates
    now = around.now
    document = Document("rates.json", in: around.folder)
    if let kept = document.read() {
      rates = kept.rates
      fetched = kept.fetched
    }
  }

  /// Fetches them because the user asks.
  package func fetch() async {
    guard !isFetching else { return }
    isFetching = true
    hasFailed = false
    tried = now()
    changed()
    do {
      let new = try await source.fetch()
      fetched = now()
      rates = new
      try document.write(Kept(rates: new, fetched: fetched))
    } catch {
      hasFailed = true
    }
    isFetching = false
    changed()
  }

  /// Fetches newer ones when they were wanted before.
  package func refresh() {
    let age = abs(now().timeIntervalSince(fetched))
    guard rates != nil, age > Self.freshness, abs(now().timeIntervalSince(tried)) > Self.pause
    else { return }
    Task { await fetch() }
  }

  package func remove() {
    do { try document.remove() } catch {
      hasFailed = true
      return
    }
    rates = nil
    fetched = .distantPast
    tried = .distantPast
    hasFailed = false
    changed()
  }
}
