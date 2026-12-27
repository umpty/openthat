import AppKit
import Foundation

/// Uses the line for a long time, and writes down what that costs.
func soak(minutes: Double) -> Never {
  open()
  check("it runs", waitFor(20) { running() != nil } != nil)
  wait(3)
  guard let process = running()?.processIdentifier, let first = Usage(process) else { exit(1) }
  let words = [
    "safari", "te", "sys", "disp", "2*21", "5 ft in cm", "calculator", "zzz", "mus", "s",
  ]
  let start = Date()
  var (nextReport, rounds, shown) = (start.addingTimeInterval(60), 0, 0)
  var sizes: [Double] = []
  while Date().timeIntervalSince(start) < minutes * 60 {
    if callLine() != nil { shown += 1 }
    type(words[rounds % words.count])
    for _ in 0..<5 { key(Key.down) }
    for _ in 0..<3 { key(Key.up) }
    key(Key.escape)
    _ = waitFor(2) { !isLineShown() }
    rounds += 1
    if rounds % 40 == 0 {
      open()
      _ = waitFor(5) { settings() != nil }
      wait(1)
      key(13, .maskCommand)
      _ = waitFor(5) { settings() == nil }
    }
    guard Date() >= nextReport, let now = Usage(process) else { continue }
    nextReport = nextReport.addingTimeInterval(60)
    sizes.append(Double(now.bytes) / 1e6)
    print(
      "     \(Int(Date().timeIntervalSince(start))) s: \(Double(now.bytes) / 1e6) MB,",
      "\(now.seconds - first.seconds) s of processor time, \(rounds) rounds")
  }
  picture("soak")
  let leaks = run("/usr/bin/leaks", "--quiet", "\(process)")
  print(leaks.split(separator: "\n").filter { $0.contains("leaks for") }.joined(separator: "\n"))
  check("the line came every time", shown > rounds * 99 / 100, "\(shown) of \(rounds)")
  let early = sizes.dropFirst(3).prefix(5).max() ?? 0
  let late = sizes.suffix(5).max() ?? .infinity
  check("memory stays flat", late < early * 1.1 + 2, "\(early) MB, then \(late) MB")
  check("it stays small", late < 100, "\(late) MB")
  let used = (Usage(process)?.seconds ?? .infinity) - first.seconds
  check("it uses a small part of one core", used / (minutes * 60) < 0.25, "\(used) s")
  quit()
  exit(failures == 0 ? 0 : 1)
}
