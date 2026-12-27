import CoreServices
import Foundation
package import OpenthatCore
package import OpenthatInterface

/// Asks the index of Spotlight for files. There is no index of our own.
package final class SpotlightFinder: FileFinder {
  private nonisolated static let most = 200
  private nonisolated static let mostShown = 30

  private var running: Task<[URL], Never>?
  private var wanted: String?

  package init() {}

  package func files(named text: String) async -> [Entry]? {
    wanted = text
    // One question at a time. While it runs, only the last text that was typed waits for its turn.
    _ = await running?.value
    guard wanted == text, !Task.isCancelled else { return nil }
    let task = Task { await Self.ask(text) }
    running = task
    let found = await task.value
    guard wanted == text else { return nil }
    return found.compactMap(SystemCatalog.file)
  }

  /// The words of the text as a question to Spotlight, without the signs that have a meaning there.
  package nonisolated static func question(_ text: String) -> String? {
    let words = text.split(whereSeparator: \.isWhitespace).prefix(8).map { word in
      word.flatMap { "\\\"*'?".contains($0) ? "\\\($0)" : String($0) }.map(String.init).joined()
    }
    guard !words.isEmpty else { return nil }
    let names = words.map { "kMDItemFSName == \"*\($0)*\"cd" }
    return (names + ["kMDItemContentTypeTree != \"com.apple.application-bundle\""])
      .joined(separator: " && ")
  }

  @concurrent
  private nonisolated static func ask(_ text: String) async -> [URL] {
    guard let question = question(text),
      let query = MDQueryCreate(
        kCFAllocatorDefault, question as CFString, nil, [kMDItemLastUsedDate] as CFArray)
    else { return [] }
    MDQuerySetSearchScope(query, [kMDQueryScopeHome] as CFArray, 0)
    MDQuerySetSortOptionFlagsForAttribute(
      query, kMDItemLastUsedDate, kMDQueryReverseSortOrderFlag.rawValue)
    MDQuerySetMaxCount(query, most)
    guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
    let library = URL.libraryDirectory.path + "/"
    var found: [URL] = []
    for index in 0..<MDQueryGetResultCount(query) {
      // SAFETY: the result belongs to the query, which lives until the end of this function.
      guard let pointer = unsafe MDQueryGetResultAtIndex(query, index) else { continue }
      let item = unsafe Unmanaged<MDItem>.fromOpaque(pointer).takeUnretainedValue()
      guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String,
        !path.hasPrefix(library), !path.contains("/.")
      else { continue }
      found.append(URL(filePath: path))
      if found.count == mostShown { break }
    }
    return withExtendedLifetime(query) { found }
  }
}
