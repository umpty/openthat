import AppKit
import OpenthatCore

/// The pictures in front of the rows. They are drawn once and come after the text, which never waits for them.
final class Symbols {
  private static let most = 200

  private let source: any SymbolSource
  private var pictures: [String: NSImage] = [:]
  private var order: [String] = []
  private var waiting: Set<String> = []
  var arrived: () -> Void = {}

  init(source: any SymbolSource) { self.source = source }

  static func sign(_ name: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: Theme.Face.title.pointSize, weight: .regular))
  }

  func picture(for row: Row, scale: CGFloat) -> NSImage? {
    let entry: Entry
    switch row {
    case .entry(let shown) where shown.kind == .snippet: return Self.sign("text.quote")
    case .entry(let shown) where shown.kind == .window: return Self.sign("macwindow")
    case .entry(let shown): entry = shown
    case .getRates, .gettingRates: return Self.sign("arrow.down.circle")
    case .failure: return Self.sign("exclamationmark.triangle")
    }
    let key = "\(scale) \(entry.id)"
    if let picture = pictures[key] { return picture }
    if waiting.insert(key).inserted {
      Task {
        let size = Theme.Size.symbol
        let drawn = await source.symbol(of: entry, size: size, scale: scale)
        waiting.remove(key)
        guard let drawn else { return }
        pictures[key] = NSImage(cgImage: drawn, size: NSSize(width: size, height: size))
        order.append(key)
        if order.count > Self.most { pictures[order.removeFirst()] = nil }
        arrived()
      }
    }
    return nil
  }
}
