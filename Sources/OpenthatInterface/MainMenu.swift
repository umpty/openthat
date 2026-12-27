package import AppKit

/// The menus that give the windows and the line their shortcuts.
package enum Menus {
  package static func main(settings target: AnyObject, _ settings: Selector) -> NSMenu {
    let main = NSMenu()
    let application = submenu("openthat", in: main)
    add("Settings…", settings, ",", to: application).target = target
    application.addItem(.separator())
    add("Quit openthat", #selector(NSApplication.terminate), "q", to: application)
    let edit = submenu("Edit", in: main)
    add("Undo", Selector(("undo:")), "z", to: edit)
    add("Redo", Selector(("redo:")), "Z", to: edit)
    edit.addItem(.separator())
    add("Cut", #selector(NSText.cut), "x", to: edit)
    add("Copy", #selector(NSText.copy(_:)), "c", to: edit)
    add("Paste", #selector(NSText.paste), "v", to: edit)
    add("Select All", #selector(NSText.selectAll), "a", to: edit)
    let window = submenu("Window", in: main)
    add("Close", #selector(NSWindow.performClose), "w", to: window)
    return main
  }

  /// What hangs below the mark in the menu bar.
  package static func mark(target: AnyObject, open: Selector, settings: Selector) -> NSMenu {
    let menu = NSMenu()
    add("Open", open, "", to: menu).target = target
    add("Settings…", settings, "", to: menu).target = target
    menu.addItem(.separator())
    add("Quit openthat", #selector(NSApplication.terminate), "", to: menu)
    return menu
  }

  private static func submenu(_ title: String, in main: NSMenu) -> NSMenu {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let menu = NSMenu(title: title)
    item.submenu = menu
    main.addItem(item)
    return menu
  }

  @discardableResult
  private static func add(_ title: String, _ action: Selector, _ key: String, to menu: NSMenu)
    -> NSMenuItem
  {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    menu.addItem(item)
    return item
  }
}
