package import OpenthatCore
package import SwiftUI

package struct WindowSettings: View {
  private static let groups: [(String, [WindowLayout])] = [
    ("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf]),
    ("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
    ("Thirds", [.leftThird, .middleThird, .rightThird, .leftTwoThirds, .rightTwoThirds]),
    ("Window", [.whole, .middle, .nextScreen, .back]),
  ]

  private let windows: any Windows
  private let shortcuts: [WindowLayout: ShortcutModel]
  @State private var isAllowed: Bool

  package init(windows: any Windows, shortcuts: [ShortcutModel]) {
    self.windows = windows
    self.shortcuts = shortcuts.reduce(into: [:]) {
      if case .window(let layout) = $1.action { $0[layout] = $1 }
    }
    _isAllowed = State(initialValue: windows.isAllowed)
  }

  package var body: some View {
    Form {
      Section {
        LabeledContent("Move windows of other programs") {
          if isAllowed {
            Text("Allowed").foregroundStyle(.secondary)
          } else {
            Button("Allow", action: windows.ask)
          }
        }
        LabeledContent("Shortcuts") {
          Button("Use common ones", action: useCommon)
          Button("Remove all") { for model in shortcuts.values { model.set(nil) } }
            .disabled(!shortcuts.values.contains { $0.shortcut != nil })
        }
      }
      ForEach(Self.groups, id: \.0) { name, layouts in
        Section(name) {
          ForEach(layouts, id: \.self) { layout in
            if let model = shortcuts[layout] { ShortcutRow(layout.title, model) }
          }
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: Theme.Size.settings, height: Theme.Size.wideSettings.height)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in isAllowed = windows.isAllowed }
  }

  /// Only where there is none yet.
  private func useCommon() {
    for (layout, model) in shortcuts where model.shortcut == nil { model.set(layout.common) }
  }
}
