package import Foundation
package import OpenthatCore

/// Knows what is searched in the history, what is chosen and what that looks like.
package final class ClipModel {
  package private(set) var text = ""
  package private(set) var clips: [Clip] = []
  package private(set) var chosen: Clip.ID?
  /// What was copied, of the chosen one.
  package private(set) var contents: Copied?
  package private(set) var problem: String?
  package var changed: () -> Void = {}
  package var finished: () -> Void = {}
  package let history: History
  private let around: Surroundings
  private var folded: [Clip.ID: Data] = [:]
  /// The one that `contents` belongs to, or will.
  private var loaded: Clip.ID?
  private var loading: Task<Void, Never>?

  package init(around: Surroundings, history: History) {
    self.around = around
    self.history = history
    history.changed = { [weak self] in self?.refresh() }
  }

  package var selection: Int? { clips.firstIndex { $0.id == chosen } }
  package var clip: Clip? { selection.map { clips[$0] } }
  package var pastes: Bool { around.paster.isAllowed }

  package func isLoaded() async { await loading?.value }

  private static func fold(_ text: String) -> Data {
    Data(
      text.folding(
        options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil
      )
      .utf8)
  }

  package func clear() {
    text = ""
    problem = nil
    chosen = nil
    refresh()
  }

  package func type(_ new: String) {
    guard new != text else { return }
    text = new
    chosen = nil
    refresh()
  }

  /// Every word has to be in it.
  private func refresh() {
    let words = text.split(whereSeparator: \.isWhitespace).map { Self.fold(String($0)) }
    let all = history.clips
    let known = Set(all.map(\.id))
    folded = folded.filter { known.contains($0.key) }
    for clip in all where folded[clip.id] == nil {
      folded[clip.id] = Self.fold(clip.kind == .picture ? clip.title : clip.text)
    }
    clips = all.filter { clip in
      words.allSatisfy { folded[clip.id]?.range(of: $0) != nil }
    }
    if history.hasFailed { problem = "Could not change the history" }
    choose(selection ?? 0)
  }

  package func select(_ index: Int) {
    if clips.indices.contains(index), clips[index].id != chosen { choose(index) }
  }

  package func move(by count: Int) {
    if let selection { select(min(max(selection + count, 0), clips.count - 1)) }
  }

  private func choose(_ index: Int) {
    let next = clips.indices.contains(index) ? clips[index] : nil
    chosen = next?.id
    if next?.id != loaded {
      loaded = next?.id
      contents = nil
      loading?.cancel()
      loading = next.map { clip in
        Task {
          let found = await history.contents(of: clip)
          guard !Task.isCancelled, chosen == clip.id else { return }
          contents = found
          if found == nil { problem = "No longer there" }
          changed()
        }
      }
    }
    changed()
  }

  /// Puts the chosen one on the clipboard, and into the program in front when macOS allows that.
  package func use() async {
    guard let clip else { return }
    guard let copied = await history.contents(of: clip) else {
      problem = "No longer there"
      return changed()
    }
    guard around.paster.copy(copied) else {
      problem = "Could not copy"
      return changed()
    }
    history.use(clip)
    finished()
    if around.paster.isAllowed { around.paster.paste() }
  }

  package func remove() {
    guard let selection else { return }
    let clip = clips[selection]
    history.remove(clip)
    // The next one takes its place at once.
    chosen = clips.indices.contains(selection + 1) ? clips[selection + 1].id : nil
    if chosen == nil, selection > 0 { chosen = clips[selection - 1].id }
  }

  package func allowPasting() { around.paster.ask() }

  package func name(of source: String) -> String? { around.programName(source) }
  package var now: Date { around.now() }
  package var locale: Locale { around.locale() }
}
