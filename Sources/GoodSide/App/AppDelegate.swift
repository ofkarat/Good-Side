// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let settings = Settings(defaults: AppPaths.defaults)
    private(set) lazy var desk = Desk(settings: settings)
    private lazy var updates = UpdateController(defaults: AppPaths.defaults)
    private lazy var places = WindowPlaces(defaults: AppPaths.defaults)
    private lazy var plates = Plates(settings: settings)
    private lazy var panel: PanelController = PanelController { [unowned self] in
        PanelView(settings: settings, desk: desk, openWindow: { [weak self] page in
            self?.panel.close()
            self?.showWindow(page)
        }, close: { [weak self] in self?.panel.close() })
    }
    private lazy var statusItem: StatusItemController = StatusItemController(settings: settings, panel: panel, drop: { [weak self] in self?.drop($0) }, openWindow: { [weak self] in self?.showWindow(nil) }, openSettings: { [weak self] in self?.showWindow(.settings) })
    private let navigation = Navigation()
    private(set) var window: NSWindow?
    private var subscriptions: Set<AnyCancellable> = []
    private var systemLook: NSKeyValueObservation?
    private var updateSheet: NSWindow?
    /// Files that came before the app was ready.
    private var waiting: [URL] = []
    private var isReady = false

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        if ApplicationsMover.offerIfNeeded() {
            NSApp.terminate(nil)
            return
        }
        connect()
        DispatchQueue.global(qos: .utility).async { EventLog.shared.tidy() }
        DockIcon.show(settings.icon)
        NSApp.mainMenu = makeMenu()
        statusItem.update()
        // At login the window comes back only when it was open the last time.
        let isLogin = LoginItem.opened(by: event) || DryRun.opensAtLogin
        if !isLogin { showWindow(nil) } else if settings.isWindowOpen { showWindow(nil, quietly: true) }
        updates.schedule()
        leaveDock()
        isReady = true
        if !waiting.isEmpty { open(waiting) }
        waiting = []
    }

    /// Files dropped onto the icon in the Dock, or "Open With" in Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        if isReady { open(urls) } else { waiting += urls }
    }

    private func open(_ urls: [URL]) {
        if !navigation.page.isWork { navigation.page = .blur }
        showWindow(navigation.page)
        desk.library.add(urls)
    }

    /// Files dropped onto the moon in the menu bar.
    private func drop(_ urls: [URL]) {
        guard let block = settings.panel.first else { return }
        guard let missing = desk.quick.missing(for: block) else { return desk.quick.take(urls, block) }
        panel.close()
        showWindow(missing.page)
    }

    private func connect() {
        panel.onChange = { [weak self] in
            guard let self else { return }
            self.statusItem.item?.button?.highlight(self.panel.isShown)
            if !self.panel.isShown { self.tidy() }
        }
        systemLook = NSApp.observe(\.effectiveAppearance, options: .initial) { [weak self] app, _ in
            MainActor.assumeIsolated {
                let isDark = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                if self?.settings.isSystemDark != isDark { self?.settings.isSystemDark = isDark }
            }
        }
        for saver in [desk.saver, desk.quick.saver] { saver.onFinish = { [weak self, weak saver] text, isGood in if let saver { self?.tell(text, saver, isGood) } } }
        updates.onFound = { [weak self] byHand in self?.offerUpdate(byHand: byHand) }
        updates.mayReplace = { [weak self] in self?.isIdle ?? false }
        updates.onInstalled = { [weak self] in
            self?.closeUpdate()
            Relaunch.afterQuit(Bundle.main.bundleURL)
            NSApp.terminate(nil)
        }

        // Values arrive before they are stored, so the reaction waits for the next turn of the run loop.
        func react<P: Publisher>(to publisher: P, _ action: @escaping @MainActor (AppDelegate) -> Void) where P.Failure == Never {
            publisher.receive(on: DispatchQueue.main)
                .sink { [weak self] _ in MainActor.assumeIsolated { if let self { action(self) } } }
                .store(in: &subscriptions)
        }
        react(to: settings.$language.dropFirst()) { $0.languageChanged() }
        react(to: settings.$icon.dropFirst()) { DockIcon.show($0.settings.icon) }
        react(to: settings.$showsInMenuBar.dropFirst()) { me in
            me.statusItem.update()
            me.leaveDock()
        }
        for saver in [desk.saver, desk.quick.saver] { react(to: saver.$progress.removeDuplicates { ($0 == nil) == ($1 == nil) }) { $0.updates.isHeld = $0.desk.isBusy } }
        react(to: navigation.$page) { $0.window?.title = $0.navigation.page.title }

        let center = NotificationCenter.default
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (AppDelegate) -> Void) {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            }
        }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { $0.updates.schedule() }
        // The 12/24-hour clock, the region or the language of the system.
        observe(center, NSLocale.currentLocaleDidChangeNotification) { me in
            Loc.apply(me.settings.language)
            me.languageChanged()
        }
        // The Dock and the resolution are among it too.
        observe(center, NSApplication.didChangeScreenParametersNotification) { $0.displaysChanged() }
        observe(DistributedNotificationCenter.default(), SingleInstance.showRequest) { $0.showWindow(nil) }
    }

    /// Nothing is being done that an update or the panel would interrupt.
    private var isIdle: Bool { !desk.isBusy }

    private func displaysChanged() {
        if let window, window.isVisible, !window.isMiniaturized { places.place(window) }
        places.displaysChanged()
    }

    private func languageChanged() {
        NSApp.mainMenu = makeMenu()
        window?.title = navigation.page.title
        WindowFactory.turn(window)
        settings.objectWillChange.send()
    }

    private func makeMenu() -> NSMenu {
        MainMenu.make(target: self, MainMenu.Actions(about: #selector(showAbout), settings: #selector(showSettings), support: #selector(showSupport), open: #selector(chooseFiles), save: #selector(saveFiles), saveThis: #selector(saveThis), saveFrame: #selector(saveFrame),
                                                     zoomIn: #selector(zoomIn), zoomOut: #selector(zoomOut), showAll: #selector(showAll)))
    }

    // MARK: Window

    /// "quietly": macOS opens the app at login, and the user may be busy with something else already.
    private func showWindow(_ page: Page?, quietly: Bool = false) {
        // A new window begins with the work, not with the settings.
        if let page { navigation.page = page } else if window == nil, !navigation.page.isWork { navigation.page = .blur }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if window == nil {
            let new = WindowFactory.main(MainView(settings: settings, navigation: navigation, updates: updates, desk: desk))
            new.title = navigation.page.title
            new.delegate = self
            window = new
        }
        guard let window else { return }
        settings.isWindowOpen = true
        let isBack = enterDock()
        if !window.isVisible, !window.isMiniaturized { places.place(window) }
        if quietly {
            window.orderFront(nil)
        } else {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            // An app that has just come back to the Dock gets its menus only with the second call.
            if isBack { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { NSApp.activate() } }
        }
        // No field is being edited until the user chooses one.
        DispatchQueue.main.async { if window.attachedSheet == nil { window.makeFirstResponder(nil) } }
        offerUpdate(byHand: false)
    }

    /// Whether the icon has just come back.
    private func enterDock() -> Bool {
        guard NSApp.activationPolicy() != .regular else { return false }
        NSApp.setActivationPolicy(.regular)
        DockIcon.show(settings.icon)
        return true
    }

    /// No window is open: the icon leaves the Dock, unless the user keeps it there. The app goes on in the menu bar.
    private func leaveDock() {
        // The next window may be on its way already.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            guard !panel.isShown, NSApp.activationPolicy() == .regular, !DockIcon.isNeeded(hasWindow: window != nil, showsInMenuBar: settings.showsInMenuBar, closing: settings.closing) else { return }
            NSApp.setActivationPolicy(.accessory)
            // macOS puts everything of the app away with the icon, but the plate must stay.
            plates.stay()
            sayWhereItIs()
        }
    }

    /// Only the first time the icon leaves the Dock, so that nobody thinks the app is gone, and never over another plate.
    private func sayWhereItIs() {
        guard !settings.hasSaidWhereItIs, !plates.isShown else { return }
        settings.hasSaidWhereItIs = true
        plates.show(for: 5, ReportPlate(title: L("I am up here, in the menu bar")) { [weak self] in self?.plates.hide() })
    }

    @objc private func showSettings() { showWindow(.settings) }
    @objc private func showAbout() { showWindow(.about) }
    @objc private func showSupport() { showWindow(.support) }

    @objc private func chooseFiles() {
        let urls = Desk.choose()
        if !urls.isEmpty { open(urls) }
    }

    @objc private func saveFiles() { desk.saver.save(desk.library.files) }
    @objc private func saveThis() { if let file = desk.library.file { desk.saver.save([file]) } }
    @objc private func saveFrame() {
        desk.playback.pause()
        if let file = desk.library.file { desk.saver.saveFrame(of: file) }
    }
    @objc private func zoomIn() { desk.lens.step(1) }
    @objc private func zoomOut() { desk.lens.step(-1) }
    @objc private func showAll() { desk.lens.reset() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let hasPicture = window != nil && navigation.page.isWork && desk.library.file?.phase == .ready
        switch item.action {
        case #selector(saveFiles): return !desk.library.files.isEmpty && !desk.saver.isBusy
        case #selector(saveThis): return desk.library.files.count > 1 && !desk.saver.isBusy
        case #selector(saveFrame): return hasPicture && desk.library.file?.kind == .video && !desk.saver.isBusy
        case #selector(zoomIn): return hasPicture && desk.lens.canGoIn
        case #selector(zoomOut), #selector(showAll): return hasPicture && desk.lens.canGoOut
        default: return true
        }
    }

    /// "Undo" in the menu takes back what was done with the covers.
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { desk.library.undo }

    /// The red button and Command-W: what comes after them is the choice of the user.
    /// Quitting begins right here, as with Command-Q. Begun from the main queue it would hold up everything it has to wait for.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        settings.isWindowOpen = false
        guard settings.closing == .quit else { return true }
        NSApp.terminate(nil)
        return false
    }

    /// The window is built anew the next time: a closed one takes neither memory nor time.
    func windowWillClose(_ notification: Notification) {
        guard let old = notification.object as? NSWindow, old === window else { return }
        window = nil
        DispatchQueue.main.async { [self] in
            old.contentViewController = nil
            desk.playback.close()
            tidy()
        }
    }

    /// Nothing is open: what was needed only for drawing goes back to macOS.
    private func tidy() {
        guard window == nil, !panel.isShown else { return }
        AppImages.forget()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        leaveDock()
    }

    /// An open sheet must not hold up a restart of the Mac.
    func windowWillBeginSheet(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        DispatchQueue.main.async { window.attachedSheet?.preventsApplicationTerminationWhenModal = false }
    }

    /// A new version found meanwhile waited for this.
    func windowDidEndSheet(_ notification: Notification) {
        DispatchQueue.main.async { [self] in offerUpdate(byHand: false) }
    }

    func windowDidMove(_ notification: Notification) { if let window { places.remember(window) } }
    func windowDidResize(_ notification: Notification) { if let window { places.remember(window) } }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // At login macOS may ask twice: for the login item and for the last session.
        if !LoginItem.opened(by: NSAppleEventManager.shared().currentAppleEvent) { showWindow(nil) }
        return false
    }

    /// Half-made copies are thrown away: the question comes first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard desk.isBusy, !DryRun.isOn else { return .terminateNow }
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = L("I am still saving. Quit anyway?")
        alert.informativeText = L("Copies that are not finished will be gone. The originals are safe.")
        alert.addButton(withTitle: L("Don't Quit"))
        alert.addButton(withTitle: L("Quit"))
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    // MARK: Plates

    /// The files are saved, or some of them could not be.
    private func tell(_ text: String, _ saver: Saver, _ isGood: Bool) {
        if settings.playsSounds, isGood { Sounds.play() }
        // Whoever is looking at the window or at the panel sees it there, and Finder shows the files by itself if it is asked to.
        let isSeen = saver === desk.saver ? NSApp.isActive && window?.isVisible == true : panel.isShown, results = saver.results
        guard settings.tellsWhenDone, !isSeen, results.isEmpty || !settings.showsResult else { return }
        plates.show(for: 8, ReportPlate(title: "Good Side", text: text) { [weak self] in
            self?.plates.hide()
            if results.isEmpty { self?.showWindow(nil) } else { NSWorkspace.shared.activateFileViewerSelecting(results) }
        })
    }

    // MARK: Updates

    /// Shows the new version in the open window. By itself only once for every version, and never in the middle of something.
    private func offerUpdate(byHand: Bool) {
        guard updates.found != nil, byHand || updates.isFresh, isIdle, updateSheet == nil else { return }
        guard let window, window.isVisible, !window.isMiniaturized, window.attachedSheet == nil else { return }
        updates.prepareOffer()
        let later = { [weak self] in
            self?.updates.postpone()
            self?.closeUpdate()
        }
        let sheet = WindowFactory.sheet(Themed(settings: settings) { [updates, icon = settings.icon] in UpdateView(updates: updates, icon: icon, close: later) })
        updateSheet = sheet
        window.beginSheet(sheet)
    }

    private func closeUpdate() {
        guard let sheet = updateSheet else { return }
        updates.cancelInstalling()
        updateSheet = nil
        sheet.sheetParent?.endSheet(sheet)
    }
}
