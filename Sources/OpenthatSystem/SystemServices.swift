package import AppKit
package import OpenthatCore
package import OpenthatInterface
import ServiceManagement
import UniformTypeIdentifiers

package final class SystemClipboard: Clipboard {
  private let pasteboard: NSPasteboard

  package init(pasteboard: NSPasteboard) { self.pasteboard = pasteboard }

  package func write(_ text: String) -> Bool {
    pasteboard.clearContents()
    // The mark keeps it out of our own history.
    pasteboard.setData(Data(), forType: .init(ClipRules.own))
    return pasteboard.setString(text, forType: .string)
  }
}

package final class SystemLoginItem: LoginItem {
  package init() {}

  package var state: LoginState {
    switch SMAppService.mainApp.status {
    case .enabled: .on
    case .requiresApproval: .refused
    default: .off
    }
  }

  package func setEnabled(_ isEnabled: Bool) throws {
    if isEnabled {
      try SMAppService.mainApp.register()
    } else {
      try SMAppService.mainApp.unregister()
    }
  }

  package func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

package final class SystemOpener: Opener {
  package init() {}

  package func open(_ url: URL) async -> Bool {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    do {
      if url.pathExtension.lowercased() == "app" {
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
      } else {
        _ = try await NSWorkspace.shared.open(url, configuration: configuration)
      }
      return true
    } catch {
      return false
    }
  }

  package func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
}

package final class SystemSymbols: SymbolSource {
  package init() {}

  @concurrent
  package nonisolated func symbol(of entry: Entry, size: CGFloat, scale: CGFloat) async -> CGImage?
  {
    let source = entry.symbol ?? entry.url
    let image: NSImage
    if source.isFileURL {
      image = NSWorkspace.shared.icon(forFile: source.path)
    } else if let type = UTType(
      source.absoluteString.replacing("type:", with: "", maxReplacements: 1))
    {
      image = NSWorkspace.shared.icon(for: type)
    } else {
      return nil
    }
    let pixels = Int(size * scale)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      // SAFETY: the context makes and owns its memory.
      let context = unsafe CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    // Only this small copy is kept. The picture of the system can be a megabyte.
    let area = NSRect(x: 0, y: 0, width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: area)
    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()
  }
}

/// The one address that this program ever asks for something, and only after the user did.
package final class BankRates: RatesSource {
  private static let patience: TimeInterval = 10

  package enum Problem: Error { case wrongAnswer }

  package init() {}

  package func fetch() async throws -> Rates {
    guard let address = URL(string: Rates.address) else { throw Problem.wrongAnswer }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = Self.patience
    configuration.timeoutIntervalForResource = Self.patience
    configuration.httpCookieStorage = nil
    let session = URLSession(configuration: configuration)
    defer { session.finishTasksAndInvalidate() }
    let (bytes, response) = try await session.bytes(from: address)
    guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.host() == address.host()
    else { throw Problem.wrongAnswer }
    var data = Data()
    for try await byte in bytes {
      data.append(byte)
      guard data.count <= Rates.mostBytes else { throw Problem.wrongAnswer }
    }
    guard let rates = Rates(xml: data) else { throw Problem.wrongAnswer }
    return rates
  }
}
