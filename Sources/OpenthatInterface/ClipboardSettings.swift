import OpenthatCore
package import SwiftUI
import UniformTypeIdentifiers

package struct ClipboardSettings: View {
  private let settings: SettingsModel
  private let shortcut: ShortcutModel
  @State private var isChoosing = false
  @State private var isDeleting = false

  package init(settings: SettingsModel, shortcut: ShortcutModel) {
    self.settings = settings
    self.shortcut = shortcut
  }

  package var body: some View {
    Form {
      Section {
        Toggle(
          "Clipboard history",
          isOn: Binding(
            get: { settings.preferences.keepsClipboard }, set: { settings.keepClipboard($0) }))
        if settings.history.access == .refused {
          LabeledContent("Not allowed by macOS") {
            Button("Open System Settings", action: settings.around.watch.openSettings)
          }
        }
        ShortcutRow("Shortcut", shortcut)
        LabeledContent("Paste into other programs") {
          if settings.pastes {
            Text("Allowed").foregroundStyle(.secondary)
          } else {
            Button("Allow", action: settings.around.paster.ask)
          }
        }
        Picker("Keep for", selection: settings.binding(\.clipboardDays)) {
          ForEach(Preferences.daysToChoose, id: \.self) { days in
            Text(days == 1 ? "1 day" : "\(days) days").tag(days)
          }
        }
        LabeledContent("\(settings.history.clips.count) kept") {
          Button("Delete all") { isDeleting = true }.disabled(settings.history.clips.isEmpty)
        }
        if settings.history.hasFailed { Failure("Could not change the history") }
      }
      Section("Never keep copies from") {
        LabeledContent("Password managers") { Text("Always").foregroundStyle(.secondary) }
        ForEach(settings.leftOut, id: \.id) { program in
          LabeledContent(program.name) {
            Button("Remove") { settings.update { $0.leftOut.remove(program.id) } }
          }
        }
        Button("Add application") { isChoosing = true }
      }
    }
    .formStyle(.grouped)
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: Theme.Size.settings)
    .onAppear(perform: settings.refresh)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in settings.refresh() }
    .fileImporter(
      isPresented: $isChoosing, allowedContentTypes: [.application], allowsMultipleSelection: true
    ) { result in
      if case .success(let programs) = result { settings.leaveOut(programs) }
    }
    .fileDialogDefaultDirectory(URL(filePath: "/Applications"))
    .confirmationDialog(
      "Delete all \(settings.history.clips.count) copies?", isPresented: $isDeleting
    ) {
      Button("Delete all", role: .destructive, action: settings.history.removeAll)
    }
  }
}
