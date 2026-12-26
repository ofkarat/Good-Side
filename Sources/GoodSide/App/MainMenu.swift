// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// The menu bar menus, in the language chosen in the app.
@MainActor
enum MainMenu {
    struct Actions { let about, settings, support, open, save, saveThis, saveFrame, zoomIn, zoomOut, showAll: Selector }

    static func make(target: AppDelegate, _ actions: Actions) -> NSMenu {
        let main = NSMenu()

        let app = add("Good Side", to: main)
        app.addItem(withTitle: L("About Good Side"), action: actions.about, keyEquivalent: "").target = target
        app.addItem(.separator())
        app.addItem(withTitle: L("Settings…"), action: actions.settings, keyEquivalent: ",").target = target
        app.addItem(.separator())
        app.addItem(withTitle: L("Hide Good Side"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = app.addItem(withTitle: L("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: L("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: L("Quit Good Side"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = add(L("File"), to: main)
        file.addItem(withTitle: L("Open…"), action: actions.open, keyEquivalent: "o").target = target
        file.addItem(.separator())
        file.addItem(withTitle: L("Save"), action: actions.save, keyEquivalent: "s").target = target
        let only = file.addItem(withTitle: L("Only this one"), action: actions.saveThis, keyEquivalent: "s")
        only.keyEquivalentModifierMask = [.command, .option]
        only.target = target
        let frame = file.addItem(withTitle: L("Save this frame as a photo"), action: actions.saveFrame, keyEquivalent: "s")
        frame.keyEquivalentModifierMask = [.command, .shift]
        frame.target = target

        // Copying the texts that can be selected needs the usual editing commands.
        let edit = add(L("Edit"), to: main)
        edit.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let view = add(L("View"), to: main)
        view.addItem(withTitle: L("Zoom In"), action: actions.zoomIn, keyEquivalent: "+").target = target
        view.addItem(withTitle: L("Zoom Out"), action: actions.zoomOut, keyEquivalent: "-").target = target
        view.addItem(withTitle: L("Whole Picture"), action: actions.showAll, keyEquivalent: "0").target = target

        let window = add(L("Window"), to: main)
        window.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        NSApp.windowsMenu = window

        let help = add(L("Help"), to: main)
        help.addItem(withTitle: L("Support Good Side"), action: actions.support, keyEquivalent: "").target = target
        NSApp.helpMenu = help
        return main
    }

    private static func add(_ title: String, to main: NSMenu) -> NSMenu {
        let menu = NSMenu(title: title)
        menu.userInterfaceLayoutDirection = Loc.isRightToLeft ? .rightToLeft : .leftToRight
        let item = main.addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return menu
    }
}
