package import OpenthatCore
package import SwiftUI

/// Which applications and panes can be found.
package struct ResultSettings: View {
  private let settings: SettingsModel
  private let model: LineModel
  @State private var all: [Entry]
  @State private var text = ""
  @State private var showsHidden = false

  package init(settings: SettingsModel, model: LineModel) {
    self.settings = settings
    self.model = model
    _all = State(initialValue: model.installed)
  }

  private var shown: [Entry] {
    let query = Query(text)
    return all.filter { entry in
      (!showsHidden || settings.isHidden(entry))
        && (query.isEmpty || entry.names.contains { query.score($0) != nil })
    }
  }

  package var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: Theme.Space.medium) {
        TextField("Search", text: $text).textFieldStyle(.roundedBorder)
        Picker("Show", selection: $showsHidden) {
          Text("All").tag(false)
          Text("Hidden").tag(true)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
      }
      .padding(Theme.Space.large)
      Divider()
      List(shown) { entry in
        HStack {
          Text(entry.title).lineLimit(1)
          Spacer()
          Text(entry.detail).foregroundStyle(.secondary)
          Toggle(
            entry.title,
            isOn: Binding(
              get: { !settings.isHidden(entry) }, set: { settings.setHidden(!$0, entry) })
          )
          .toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
      }
      .overlay {
        if shown.isEmpty {
          Text(showsHidden && text.isEmpty ? "Nothing hidden" : "Nothing found")
            .foregroundStyle(.secondary)
        }
      }
    }
    .frame(width: Theme.Size.settings, height: Theme.Size.wideSettings.height)
    .onAppear(perform: settings.refresh)
    .task {
      model.refreshCatalog()
      await model.catalogIsRead()
      all = model.installed
    }
  }
}
