// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// The moon in the menu bar. A click opens the panel, a right click the menu, and files that are dragged to it open the panel too.
@MainActor
final class StatusItemController: NSObject, NSWindowDelegate, NSDraggingDestination {
    private let settings: Settings
    private let panel: PanelController
    private let drop: ([URL]) -> Void
    private let openWindow: () -> Void
    private let openSettings: () -> Void
    private let watch = DragWatch()
    private(set) var item: NSStatusItem?
    private var monitor: Any?

    init(settings: Settings, panel: PanelController, drop: @escaping ([URL]) -> Void, openWindow: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.settings = settings
        self.panel = panel
        self.drop = drop
        self.openWindow = openWindow
        self.openSettings = openSettings
        super.init()
        watch.isNear = { [weak self] point in self?.place(at: point).map { PanelPlace.approach(to: $0.sign).contains(point) } ?? false }
        watch.onArrive = { [weak self] in self?.meet($0) }
        watch.onMove = { [weak self] in self?.panel.follow($0, isLetGo: $1) }
    }

    /// Called at the launch and when the user turns the sign on or off.
    func update() {
        if settings.showsInMenuBar { if item == nil { create() } } else { remove() }
    }

    private func create() {
        let new = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        new.button?.image = AppImages.moon(height: 15)
        new.button?.setAccessibilityLabel("Good Side")
        new.button?.target = self
        new.button?.action = #selector(press)
        new.button?.sendAction(on: .leftMouseDown)
        // The button must not see a click that opens the menu: the menu takes the end of the click for itself,
        // and the button would wait for it and hold up the whole app.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.opensMenu(event) ?? false } ? nil : event
        }
        // The button is not made for dragging, but its window can be told about it.
        new.button?.window?.registerForDraggedTypes([.fileURL])
        new.button?.window?.delegate = self
        item = new
        watch.set(true)
    }

    private func remove() {
        guard let old = item else { return }
        panel.close()
        watch.set(false)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        item = nil
        NSStatusBar.system.removeStatusItem(old)
    }

    /// Where the moon stands on the display with this point. AppKit knows one of them, but every display has its own, as far from the right edge.
    private func place(at point: CGPoint) -> (sign: CGRect, screen: NSScreen)? {
        guard let button = item?.button, let window = button.window, let home = window.screen ?? NSScreen.main else { return nil }
        let sign = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }), screen != home else { return (sign, home) }
        return (CGRect(x: screen.frame.maxX - home.frame.maxX + sign.minX, y: screen.visibleFrame.maxY, width: sign.width, height: sign.height), screen)
    }

    // MARK: Files

    private func meet(_ point: CGPoint) { if let place = place(at: point) { panel.open(under: place.sign, on: place.screen, forFiles: true) } }

    func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        meet(NSEvent.mouseLocation)
        return .generic
    }

    func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { .generic }

    /// Dropped on the moon itself, where the menu bar still allows it.
    func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !urls.isEmpty { drop(urls) }
        return !urls.isEmpty
    }

    // MARK: Clicks

    private func opensMenu(_ event: NSEvent) -> Bool {
        guard let window = item?.button?.window, event.window === window,
              event.type == .rightMouseDown || event.modifierFlags.contains(.control) else { return false }
        showMenu()
        return true
    }

    @objc private func press() {
        // Since macOS 27 the menu bar takes every click for itself and only says that there was one: which button it was, the mouse still knows.
        if NSEvent.pressedMouseButtons & 2 != 0 || NSEvent.modifierFlags.contains(.control) { return showMenu() }
        if let place = place(at: NSEvent.mouseLocation) { panel.toggle(under: place.sign, on: place.screen) }
    }

    private func showMenu() {
        panel.close()
        let menu = NSMenu()
        menu.userInterfaceLayoutDirection = Loc.isRightToLeft ? .rightToLeft : .leftToRight
        menu.addItem(withTitle: L("Open Window"), action: #selector(open), keyEquivalent: "").target = self
        menu.addItem(withTitle: L("Settings…"), action: #selector(showSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Quit Good Side"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        if #available(macOS 27, *), let sign = place(at: NSEvent.mouseLocation)?.sign {
            menu.popUp(positioning: nil, at: CGPoint(x: Loc.isRightToLeft ? sign.maxX : sign.minX, y: sign.minY - PanelPlace.gap), in: nil)
        } else {
            // With a menu of its own the item would open it at every click.
            item?.menu = menu
            item?.button?.performClick(nil)
            item?.menu = nil
        }
    }

    @objc private func open() { openWindow() }
    @objc private func showSettings() { openSettings() }
}
