import AppKit
import Foundation

@main
enum Program {
  static let version = "0.1.0"
  private static let usage = """
    USAGE: openthat [--version] [--help]

    Opens applications, settings and files from one line, calculates, keeps a clipboard history and snippets, and
    arranges windows. Without an option it starts the application.

    Exit codes: 0 success, 1 failure, 2 wrong usage.
    """

  static func main() {
    switch Array(CommandLine.arguments.dropFirst()) {
    case []: start()
    case ["--version"]: write(version, to: .standardOutput, status: 0)
    case ["--help"], ["-h"]: write(usage, to: .standardOutput, status: 0)
    default: write("Unknown option\n\(usage)", to: .standardError, status: 2)
    }
  }

  private static func write(_ text: String, to output: FileHandle, status: Int32) -> Never {
    do { try output.write(contentsOf: Data("\(text)\n".utf8)) } catch { exit(1) }
    exit(status)
  }

  private static func start() {
    let delegate = ApplicationDelegate()
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
  }
}
