package import OpenthatCore
package import SwiftUI

package struct SnippetSettings: View {
  private static let places = [
    ("Date", "{date}"), ("Time", "{time}"), ("Clipboard", "{clipboard}"), ("Cursor", "{cursor}"),
  ]

  private let settings: SettingsModel
  private let snippets: Snippets
  @State private var chosen: Snippet.ID?
  @State private var draft: Snippet?

  package init(settings: SettingsModel, snippets: Snippets) {
    self.settings = settings
    self.snippets = snippets
    let first = snippets.all.first
    _chosen = State(initialValue: first?.id)
    _draft = State(initialValue: first)
  }

  package var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: Theme.Space.medium) {
        Text("Expand while typing")
        Spacer()
        if settings.preferences.expandsSnippets, !snippets.isAllowed {
          Text("Not allowed by macOS").foregroundStyle(.secondary)
          Button("Allow", action: settings.around.paster.ask)
        }
        Toggle("Expand while typing", isOn: settings.binding(\.expandsSnippets))
          .toggleStyle(.switch).labelsHidden()
      }
      .padding(Theme.Space.large)
      Divider()
      HStack(spacing: 0) {
        list.frame(width: Theme.Size.snippetList)
        Divider()
        editor.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      if snippets.hasFailed {
        Divider()
        Failure("Could not be saved").padding(Theme.Space.medium)
      }
    }
    .frame(width: Theme.Size.wideSettings.width, height: Theme.Size.wideSettings.height)
    .onAppear(perform: refresh)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in refresh() }
  }

  private func refresh() {
    settings.refresh()
    snippets.update()
  }

  private var list: some View {
    VStack(spacing: 0) {
      List(selection: $chosen) {
        ForEach(snippets.all) { snippet in
          VStack(alignment: .leading) {
            Text(snippet.title).lineLimit(1)
            Text(snippet.keyword.isEmpty ? "No keyword" : snippet.keyword).font(.callout)
              .foregroundStyle(.secondary).lineLimit(1)
          }
          .tag(snippet.id)
        }
      }
      .onChange(of: chosen) { _, id in
        if let id, id != draft?.id { draft = snippets.all.first { $0.id == id } }
      }
      .onDeleteCommand(perform: remove)
      Divider()
      HStack(spacing: Theme.Space.small) {
        Button("Add", systemImage: "plus") {
          chosen = nil
          draft = Snippet(name: "", keyword: "", text: "")
        }
        Button("Remove", systemImage: "minus", action: remove).disabled(draft == nil)
        Spacer()
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .padding(Theme.Space.small)
    }
  }

  private func remove() {
    guard let draft else { return }
    snippets.remove(draft.id)
    self.draft = snippets.all.first
    chosen = self.draft?.id
  }

  @ViewBuilder private var editor: some View {
    if let draft {
      VStack(alignment: .leading, spacing: Theme.Space.medium) {
        Grid(alignment: .leading, verticalSpacing: Theme.Space.medium) {
          GridRow {
            Text("Name")
            TextField("Name", text: part(\.name)).labelsHidden()
          }
          GridRow {
            Text("Keyword")
            TextField("Keyword", text: part(\.keyword)).labelsHidden().autocorrectionDisabled()
          }
        }
        HStack {
          Text("Text")
          Spacer()
          Menu("Insert") {
            ForEach(Self.places, id: \.1) { name, place in
              Button(name) { change { $0.text += place } }
            }
          }
          .fixedSize()
        }
        TextEditor(text: part(\.text)).font(.body.monospaced())
          .accessibilityLabel("Text")
          .overlay { Rectangle().stroke(.separator) }
        if let problem = draft.problem(among: snippets.all) {
          Text(problem.label).foregroundStyle(.secondary)
        }
      }
      .padding(Theme.Space.large)
    } else {
      Button("Add snippet") { self.draft = Snippet(name: "", keyword: "", text: "") }
    }
  }

  private func part(_ path: WritableKeyPath<Snippet, String>) -> Binding<String> {
    Binding {
      draft?[keyPath: path] ?? ""
    } set: { value in
      change { $0[keyPath: path] = value }
    }
  }

  /// What is right is kept at once. What is not stays here until it is.
  private func change(_ change: (inout Snippet) -> Void) {
    guard var next = draft else { return }
    change(&next)
    guard next != draft else { return }
    draft = next
    guard next.problem(among: snippets.all) == nil else { return }
    snippets.save(next)
    chosen = next.id
  }
}
