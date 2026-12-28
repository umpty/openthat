import Foundation
package import Observation
package import OpenthatCore

/// What somebody did on the keyboard or with the mouse, as far as snippets have to know.
package enum KeyPress: Equatable, Sendable {
  case text(String)
  case erase
  /// Anything after which the last characters no longer stand before the cursor.
  case other
}

/// A text for the program in front.
package struct Insertion: Equatable, Sendable {
  package let text: String
  /// How many characters before the cursor go first.
  package let erasing: Int
  /// How far the cursor goes back afterwards.
  package let back: Int

  package init(text: String, erasing: Int, back: Int) {
    self.text = text
    self.erasing = erasing
    self.back = back
  }
}

package protocol Keyboard: AnyObject {
  /// Whether macOS lets this program hear and press keys in others.
  var isAllowed: Bool { get }
  /// The text on the clipboard, when macOS lets it through without a question.
  var clipboard: String? { get }
  /// Calls `pressed` for every key in other programs, but never in a password field.
  func start(pressed: @escaping @MainActor (KeyPress) -> Void)
  func stop()
  /// Does it in the same turn. A key that is typed while this waits would stand in the way of what has to go.
  func insert(_ insertion: Insertion)
}

/// The snippets, in the line and while typing.
@Observable
package final class Snippets: Extra {
  private static let beforeWriting = Duration.milliseconds(60)

  package private(set) var all: [Snippet]
  package private(set) var isAllowed = false
  package private(set) var hasFailed = false
  @ObservationIgnored package let scheme = "snippet"
  @ObservationIgnored private let document: Document<[Snippet]>
  @ObservationIgnored private let preferences: PreferencesStore
  @ObservationIgnored private let around: Surroundings
  @ObservationIgnored private var typing = Typing()
  @ObservationIgnored private var isListening = false
  @ObservationIgnored private var waiting: Task<Void, Never>?
  @ObservationIgnored private let pause: Duration

  package init(
    around: Surroundings, preferences: PreferencesStore, pause: Duration = .seconds(5)
  ) {
    self.around = around
    self.pause = pause
    self.preferences = preferences
    document = Document("snippets.json", in: around.folder)
    all = Array((document.read() ?? []).prefix(Snippet.most))
    typing.set(all)
  }

  package var entries: [Entry] {
    all.compactMap { snippet in
      URL(string: "\(scheme):\(snippet.id.uuidString)").map {
        Entry(
          id: "snippet:\(snippet.id.uuidString)", kind: .snippet, title: snippet.title,
          detail: snippet.keyword.isEmpty ? "Snippet" : Shown.line(snippet.keyword), url: $0,
          otherNames: [snippet.keyword])
      }
    }
  }

  private func expansion(of snippet: Snippet) -> Expansion {
    let clipboard = Expansion.needsClipboard(snippet.text) ? around.keyboard.clipboard : nil
    return Expansion(
      snippet.text,
      .init(now: around.now(), locale: around.locale(), zone: around.zone(), clipboard: clipboard))
  }

  /// Puts a chosen one into the program in front, or on the clipboard when macOS does not allow that.
  package func open(_ entry: Entry) async {
    guard let snippet = all.first(where: { "snippet:\($0.id.uuidString)" == entry.id }) else {
      return
    }
    let expansion = expansion(of: snippet)
    if around.keyboard.isAllowed {
      // The program in front needs a moment to get the keyboard back from the line.
      try? await Task.sleep(for: Self.beforeWriting)
      around.keyboard.insert(
        Insertion(text: expansion.text, erasing: 0, back: expansion.behindCursor))
    } else {
      _ = around.clipboard.write(expansion.text)
    }
  }

  /// Follows the preferences and the permission.
  package func update() {
    isAllowed = around.keyboard.isAllowed
    let isUseful = preferences.current.expandsSnippets && all.contains { !$0.keyword.isEmpty }
    let isWanted = isUseful && isAllowed
    waiting?.cancel()
    // macOS does not tell when the permission is given.
    waiting =
      isUseful && !isAllowed
      ? Task { [weak self, pause] in
        try? await Task.sleep(for: pause)
        if !Task.isCancelled { self?.update() }
      } : nil
    if isWanted, !isListening {
      around.keyboard.start { [weak self] in self?.press($0) }
    } else if !isWanted, isListening {
      around.keyboard.stop()
    }
    typing.forget()
    isListening = isWanted
  }

  private func press(_ key: KeyPress) {
    switch key {
    case .other: typing.forget()
    case .erase: typing.erase()
    case .text(let text):
      guard let match = typing.type(text) else { return }
      let expansion = expansion(of: match.snippet)
      let back = expansion.behindCursor
      let insertion = Insertion(
        text: expansion.text + match.ending, erasing: match.length,
        back: back == 0 ? 0 : back + match.ending.count)
      around.keyboard.insert(insertion)
    }
  }

  /// Keeps `snippets` when all of them are right.
  package func replace(_ snippets: [Snippet]) {
    guard snippets.count <= Snippet.most,
      !snippets.contains(where: { $0.problem(among: snippets) != nil })
    else { return }
    do {
      try document.write(snippets)
      hasFailed = false
    } catch {
      hasFailed = true
      return
    }
    all = snippets
    typing.set(snippets)
    update()
  }

  package func save(_ snippet: Snippet) {
    var next = all
    if let index = next.firstIndex(where: { $0.id == snippet.id }) {
      next[index] = snippet
    } else {
      next.append(snippet)
    }
    replace(next)
  }

  package func remove(_ id: Snippet.ID) { replace(all.filter { $0.id != id }) }
}
