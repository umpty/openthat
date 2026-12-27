import AppKit
import Foundation
import OpenthatCore
import OpenthatInterface
import Testing

@testable import OpenthatSystem

private final class NoStorage: PreferencesStorage {
  nonisolated func object(forKey key: String) -> Any? { nil }
  nonisolated func set(_ value: Any?, forKey key: String) {}
}

/// The time from a key to a line that is drawn, with everything that is on this machine.
struct SpeedTests {
  @Test(.enabled(if: ProcessInfo.processInfo.environment["OPENTHAT_MEASURE"] != nil))
  func every_key_is_answered_in_time() async throws {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "openthat-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    var choices = Choices()
    for number in 0..<500 {
      choices.add("application:/\(number)", after: Query("text \(number)"), at: .now)
    }
    try Document("choices.json", in: folder).write(choices)
    let around = Surroundings(
      now: { Date() }, locale: { Locale(identifier: "en_US") },
      zone: { .gmt }, folder: folder,
      catalog: SystemCatalog(), files: SpotlightFinder(), opener: SystemOpener(),
      symbols: SystemSymbols(), rates: BankRates(),
      clipboard: SystemClipboard(pasteboard: .withUniqueName()),
      watch: PasteboardWatch(pasteboard: .withUniqueName()),
      paster: SystemPaster(pasteboard: .withUniqueName()),
      keyboard: SystemKeyboard(pasteboard: .withUniqueName()), windows: SystemWindows(),
      login: SystemLoginItem(),
      hotKeys: CarbonHotKeys(), character: { _ in nil }, programName: { _ in nil },
      programIdentifier: { _ in nil })
    let store = PreferencesStore(storage: NoStorage())
    let model = LineModel(around: around, store: store, money: Money(around: around))
    let view = LineView(model: model, around: around)
    view.resized = { [weak view] in view?.setFrameSize(NSSize(width: 640, height: $0)) }
    model.refreshCatalog()
    await model.catalogIsRead()
    let texts = [
      "system settings", "safari", "tedi", "(12.5+3)*4", "5 ft 11 in to cm", "disk util",
    ]
    var times: [Duration] = []
    for _ in 0..<20 {
      for text in texts {
        model.clear()
        for length in 1...text.count {
          let start = ContinuousClock.now
          model.type(String(text.prefix(length)))
          view.layoutSubtreeIfNeeded()
          let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
          view.cacheDisplay(in: view.bounds, to: picture)
          times.append(ContinuousClock.now - start)
        }
      }
    }
    times.sort()
    let (middle, high, worst) = (
      times[times.count / 2], times[times.count * 99 / 100], times[times.count - 1]
    )
    print("a key: median \(middle), 99 of 100 \(high), worst \(worst), \(times.count) keys")
    #expect(high < .milliseconds(20))
  }
}
