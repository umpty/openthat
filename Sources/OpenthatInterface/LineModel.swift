package import Foundation
package import OpenthatCore

/// A line below the text.
package enum Row: Equatable, Sendable {
  case entry(Entry)
  case getRates
  case gettingRates
  case failure(String)

  package var title: String {
    switch self {
    case .entry(let entry): entry.title
    case .getRates: "Get exchange rates"
    case .gettingRates: "Getting exchange rates"
    case .failure(let text): text
    }
  }

  package var detail: String {
    switch self {
    case .entry(let entry): entry.detail
    case .getRates, .gettingRates: Rates.source
    case .failure: ""
    }
  }

  var isChoice: Bool {
    switch self {
    case .entry, .getRates: true
    case .gettingRates, .failure: false
    }
  }
}

/// What the application itself can do from the line.
package enum Command: String, CaseIterable, Sendable {
  case clipboard
  case settings
  case quit

  private static let scheme = "openthat"

  package var entry: Entry? {
    guard let url = URL(string: "\(Self.scheme):\(rawValue)") else { return nil }
    let (title, others) =
      switch self {
      case .clipboard: ("Clipboard history", ["Paste"])
      case .settings: ("openthat settings", ["Preferences"])
      case .quit: ("Quit openthat", [])
      }
    return Entry(
      id: "command:\(rawValue)", kind: .command, title: title, detail: "openthat", url: url,
      symbol: Bundle.main.bundleURL, otherNames: others)
  }

  package init?(_ url: URL) {
    guard url.scheme == Self.scheme else { return nil }
    self.init(rawValue: String(url.absoluteString.dropFirst(Self.scheme.count + 1)))
  }
}

/// More that can be found in the line, and that opens in a way of its own.
package protocol Extra: AnyObject {
  /// The scheme of the addresses of its entries.
  var scheme: String { get }
  var entries: [Entry] { get }
  /// Called when the line is gone and the program in front has the keyboard again.
  func open(_ entry: Entry) async
}

/// Knows what is typed, what that finds and what is chosen.
package final class LineModel {
  private static let shortestForFiles = 2
  private static let pauseForFiles = Duration.milliseconds(60)
  private static let filePrefix = "file:"

  package private(set) var text = ""
  package private(set) var answer: Calculator.Answer?
  package private(set) var rows: [Row] = []
  /// The row that return opens. Nothing when that is the answer, or when there is nothing.
  package private(set) var selection: Int?
  package var changed: () -> Void = {}
  /// The line has done its work.
  package var finished: () -> Void = {}
  package var commanded: (Command) -> Void = { _ in }

  package let money: Money
  package var extras: [any Extra] = []
  private let around: Surroundings
  private let store: PreferencesStore
  private let choiceDocument: Document<Choices>
  private var choices: Choices
  private var entries: [Entry] = []
  private var fileTask: Task<Void, Never>?
  private var catalogTask: Task<Void, Never>?
  private var hasMoved = false

  package init(around: Surroundings, store: PreferencesStore, money: Money) {
    self.around = around
    self.store = store
    self.money = money
    choiceDocument = Document("choices.json", in: around.folder)
    choices = choiceDocument.read() ?? Choices()
    money.changed = { [weak self] in self?.moneyChanged() }
  }

  package var hasChoices: Bool { !choices.isEmpty }

  package func forgetChoices() throws {
    try choiceDocument.remove()
    choices = Choices()
    refreshCatalog()
  }

  /// The applications and panes there are, also the hidden ones.
  package var installed: [Entry] {
    entries.filter { $0.kind == .application || $0.kind == .setting }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }

  /// Takes the chosen application or pane out of the results from now on.
  package func hide() {
    guard let selection, rows.indices.contains(selection),
      case .entry(let entry) = rows[selection], entry.kind == .application || entry.kind == .setting
    else { return }
    store.update { $0.hidden.insert(entry.id) }
    find(keepingFiles: true)
  }

  /// Looks again at what there is. What is known already can be found in the meantime.
  package func refreshCatalog() {
    guard catalogTask == nil else { return }
    let paths = choices.chosen(at: around.now()).filter { $0.hasPrefix(Self.filePrefix) }
      .map { String($0.dropFirst(Self.filePrefix.count)) }
    catalogTask = Task {
      let found = await around.catalog.entries(remembered: paths)
      catalogTask = nil
      guard found != entries else { return }
      entries = found
      if !text.isEmpty, !hasMoved { find(keepingFiles: true) }
    }
  }

  /// Waits for the list, for a test or the first start.
  package func catalogIsRead() async { await catalogTask?.value }
  package func filesAreFound() async { await fileTask?.value }

  package func clear() {
    fileTask?.cancel()
    fileTask = nil
    text = ""
    answer = nil
    rows = []
    selection = nil
    hasMoved = false
    changed()
  }

  package func type(_ new: String) {
    guard new != text else { return }
    text = new
    hasMoved = false
    find(keepingFiles: false)
    findFiles()
  }

  private var candidates: [Entry] {
    let preferences = store.current
    return entries.filter {
      if preferences.hidden.contains($0.id) { return false }
      return switch $0.kind {
      case .file: preferences.findsFiles
      case .setting: preferences.findsSettings
      case .application, .command, .snippet, .window: true
      }
    } + Command.allCases.compactMap(\.entry) + extras.flatMap(\.entries)
  }

  private func find(keepingFiles: Bool) {
    let files = keepingFiles ? foundFiles : []
    foundFiles = files
    let query = Query(text)
    var rows: [Row] = []
    answer = nil
    switch Calculator(locale: around.locale(), rates: money.rates).outcome(of: text) {
    case .answer(let found):
      answer = found
      if found.day != nil { money.refresh() }
    case .needsRates:
      rows.append(.getRates)
      if money.isFetching {
        rows = [.gettingRates]
      } else if money.hasFailed {
        rows.append(.failure("No exchange rates from \(Rates.source)"))
      }
    case nil: break
    }
    let hits = Search.hits(query, in: candidates, choices: choices, at: around.now())
    rows += hits.map { .entry($0.entry) }
    self.rows = rows + files.filter { file in !hits.contains { $0.id == file.id } }.map(Row.entry)
    selection = answer == nil ? self.rows.firstIndex(where: \.isChoice) : nil
    changed()
  }

  private var foundFiles: [Entry] = []

  /// Files come later and always below what is there, so that nothing moves away under a finger.
  private func findFiles() {
    fileTask?.cancel()
    fileTask = nil
    let wanted = text.trimmingCharacters(in: .whitespaces)
    guard store.current.findsFiles, answer == nil, rows.first != .getRates,
      Query(wanted).name.letters.count >= Self.shortestForFiles
    else { return }
    fileTask = Task {
      try? await Task.sleep(for: Self.pauseForFiles)
      guard !Task.isCancelled, let found = await around.files.files(named: wanted),
        !Task.isCancelled
      else { return }
      let hits = Search.hits(Query(wanted), in: found, choices: choices, at: around.now())
      let known = Set(
        rows.compactMap { if case .entry(let entry) = $0 { entry.id } else { nil } })
      foundFiles = hits.map(\.entry).filter { !known.contains($0.id) }
      guard !foundFiles.isEmpty else { return }
      rows += foundFiles.map(Row.entry)
      if selection == nil, answer == nil { selection = rows.firstIndex(where: \.isChoice) }
      changed()
    }
  }

  private func moneyChanged() {
    if !text.isEmpty { find(keepingFiles: true) }
  }

  package func move(by count: Int) {
    let places =
      (answer == nil ? [] : [nil]) + rows.indices.filter { rows[$0].isChoice }.map(Int?.some)
    guard let place = places.firstIndex(of: selection) else { return }
    let next = min(max(place + count, 0), places.count - 1)
    guard next != place else { return }
    hasMoved = true
    selection = places[next]
    changed()
  }

  package func select(_ index: Int) {
    guard rows.indices.contains(index), rows[index].isChoice, index != selection else { return }
    hasMoved = true
    selection = index
    changed()
  }

  /// Opens what is chosen, or copies the answer.
  package func open() async {
    guard let selection, rows.indices.contains(selection) else { return copyAnswer() }
    switch rows[selection] {
    case .gettingRates, .failure: return
    case .getRates: await money.fetch()
    case .entry(let entry):
      if let command = Command(entry.url) {
        learn(entry)
        finished()
        return commanded(command)
      }
      if let extra = extras.first(where: { $0.scheme == entry.url.scheme }) {
        learn(entry)
        finished()
        return await extra.open(entry)
      }
      let typed = text
      if await around.opener.open(entry.url) {
        learn(entry)
        finished()
      } else if text == typed {
        fail("Could not open \(entry.title)")
      }
    }
  }

  /// Shows where it is.
  package func reveal() {
    guard let selection, rows.indices.contains(selection),
      case .entry(let entry) = rows[selection], entry.url.isFileURL, entry.kind != .setting
    else { return }
    around.opener.reveal(entry.url)
    learn(entry)
    finished()
  }

  package func copyAnswer() {
    guard let answer else { return }
    if around.clipboard.write(answer.copy) { finished() } else { fail("Could not copy") }
  }

  private func fail(_ text: String) {
    rows.removeAll { !$0.isChoice }
    rows.insert(.failure(text), at: 0)
    selection = answer == nil && rows.count > 1 ? 1 : nil
    changed()
  }

  private func learn(_ entry: Entry) {
    choices.add(entry.id, after: Query(text), at: around.now())
    // A choice that is not remembered is no reason to hold somebody up.
    try? choiceDocument.write(choices)
  }
}
