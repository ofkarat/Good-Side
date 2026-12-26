// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import Combine

/// The themes, in the order they are shown in. A new one needs a case here, a name and its colors in Palette.
enum AppTheme: String, CaseIterable {
    case night, light, dark, fog, darkroom

    var isDark: Bool { self != .light && self != .fog }
}

/// In the order of the themes they go with.
enum AppIcon: String, CaseIterable { case night, paper, graphite, fog, darkroom }

/// What the red button of the window does, in the order of the settings.
enum CloseAction: String, CaseIterable {
    /// The icon stays in the Dock with its dot, as with most programs.
    case dock
    /// The icon leaves the Dock, and the app waits in the menu bar.
    case menuBar
    case quit
}

/// Where the finished files go.
enum SavingPlace: String, Codable, CaseIterable { case beside, folder, ask }

/// User settings, saved as soon as they change.
@MainActor
final class Settings: ObservableObject {
    private let defaults: UserDefaults

    // MARK: Look

    @Published var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    /// One theme by day and another by night, together with macOS.
    @Published var followsSystem: Bool { didSet { defaults.set(followsSystem, forKey: "followsSystem") } }
    @Published var dayTheme: AppTheme { didSet { defaults.set(dayTheme.rawValue, forKey: "dayTheme") } }
    @Published var nightTheme: AppTheme { didSet { defaults.set(nightTheme.rawValue, forKey: "nightTheme") } }
    /// The look of macOS now; it is not saved.
    @Published var isSystemDark = false
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: "language"); Loc.apply(language) } }
    @Published var icon: AppIcon { didSet { defaults.set(icon.rawValue, forKey: "icon") } }
    @Published var showsInMenuBar: Bool { didSet { defaults.set(showsInMenuBar, forKey: "menuBar") } }
    /// What the panel of the menu bar consists of.
    @Published var panel: PanelLayout { didSet { store(panel, "panel") } }
    @Published var closing: CloseAction { didSet { defaults.set(closing.rawValue, forKey: "closing") } }
    @Published var playsSounds: Bool { didSet { defaults.set(playsSounds, forKey: "sounds") } }
    /// Shows a plate when files are saved and the user is somewhere else.
    @Published var tellsWhenDone: Bool { didSet { defaults.set(tellsWhenDone, forKey: "tells") } }

    // MARK: Blur

    /// What is looked for in every file.
    @Published var parts: Set<BodyPart> { didSet { store(parts, "parts") } }
    @Published var cover: CoverStyle { didSet { store(cover, "cover") } }

    // MARK: Background, new versions and GIFs

    @Published var backdrop: Backdrop { didSet { store(backdrop, "backdrop") } }
    /// The user's own backgrounds, the newest first.
    @Published var backdrops: [String] { didSet { defaults.set(backdrops, forKey: "backdrops") } }
    @Published var remix: Remix { didSet { store(remix, "remix") } }
    @Published var gif: GIFPlan { didSet { store(gif, "gif") } }

    // MARK: Watermark

    @Published var mark: Mark { didSet { store(mark, "mark") } }
    @Published var marks: [SavedMark] { didSet { store(marks, "marks") } }

    // MARK: Saving

    @Published var place: SavingPlace { didSet { defaults.set(place.rawValue, forKey: "savingPlace") } }
    @Published var folder: URL? { didSet { defaults.set(folder?.path, forKey: "savingFolder") } }
    /// Goes to the end of the name.
    @Published var ending: String { didSet { defaults.set(ending, forKey: "nameEnding") } }
    @Published var options: SavingOptions { didSet { store(options, "savingOptions") } }
    @Published var showsResult: Bool { didSet { defaults.set(showsResult, forKey: "showsResult") } }

    /// The window was open when it was last heard of: a launch at login brings it back only then.
    var isWindowOpen: Bool {
        get { defaults.object(forKey: "windowIsOpen") as? Bool ?? true }
        set { if newValue != isWindowOpen { defaults.set(newValue, forKey: "windowIsOpen") } }
    }

    /// The first time the icon leaves the Dock, the app says where it has gone.
    var hasSaidWhereItIs: Bool {
        get { defaults.bool(forKey: "saidWhereItIs") }
        set { defaults.set(newValue, forKey: "saidWhereItIs") }
    }

    static let usualEnding = "-good"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let saved = Saved(defaults)
        theme = saved.theme
        followsSystem = saved.followsSystem
        dayTheme = saved.dayTheme
        nightTheme = saved.nightTheme
        language = saved.language
        icon = saved.icon
        showsInMenuBar = saved.showsInMenuBar
        panel = saved.panel
        closing = saved.closing
        playsSounds = saved.playsSounds
        tellsWhenDone = saved.tellsWhenDone
        parts = saved.parts
        cover = saved.cover
        backdrop = saved.backdrop
        backdrops = saved.backdrops
        remix = saved.remix
        gif = saved.gif
        mark = saved.mark
        marks = saved.marks
        place = saved.place
        folder = saved.folder
        ending = saved.ending
        options = saved.options
        showsResult = saved.showsResult
        Loc.apply(language)
    }

    private func store<T: Encodable>(_ value: T, _ key: String) { defaults.set(try? JSONEncoder().encode(value), forKey: key) }

    // MARK: Starting over

    /// What the user has chosen. Whether the window is open is not a choice.
    static let names = ["theme", "followsSystem", "dayTheme", "nightTheme", "language", "icon", "menuBar", "panel", "closing", "sounds", "tells", "parts", "cover", "backdrop", "backdrops", "remix", "gif", "mark", "marks",
                        "savingPlace", "savingFolder", "nameEnding", "savingOptions", "showsResult", "saidWhereItIs"]

    /// Something that "Reset" would put back. Themes and icons are a matter of taste and do not count.
    var isChanged: Bool {
        let usual = Saved(nil)
        var layout = panel
        layout.theme = usual.panel.theme
        let isLookUsual = language == usual.language && showsInMenuBar == usual.showsInMenuBar && layout == usual.panel && closing == usual.closing
        let areSignalsUsual = playsSounds == usual.playsSounds && tellsWhenDone == usual.tellsWhenDone
        let isWorkUsual = parts == usual.parts && cover == usual.cover && backdrop == usual.backdrop && backdrops == usual.backdrops && remix == usual.remix && gif == usual.gif && mark == usual.mark && marks == usual.marks
        let isSavingUsual = place == usual.place && folder == usual.folder && ending == usual.ending && options == usual.options && showsResult == usual.showsResult
        return !(isLookUsual && areSignalsUsual && isWorkUsual && isSavingUsual)
    }

    /// Everything as on the first day, at once in all windows.
    func reset() {
        let usual = Saved(nil)
        theme = usual.theme
        followsSystem = usual.followsSystem
        dayTheme = usual.dayTheme
        nightTheme = usual.nightTheme
        language = usual.language
        icon = usual.icon
        showsInMenuBar = usual.showsInMenuBar
        panel = usual.panel
        closing = usual.closing
        playsSounds = usual.playsSounds
        tellsWhenDone = usual.tellsWhenDone
        parts = usual.parts
        cover = usual.cover
        backdrop = usual.backdrop
        backdrops = usual.backdrops
        remix = usual.remix
        gif = usual.gif
        mark = usual.mark
        marks = usual.marks
        place = usual.place
        folder = usual.folder
        ending = usual.ending
        options = usual.options
        showsResult = usual.showsResult
        Self.names.forEach(defaults.removeObject)
    }

    // MARK: Reading

    /// The theme for now.
    var shownTheme: AppTheme { followsSystem ? isSystemDark ? nightTheme : dayTheme : theme }
}

/// What is saved, and the usual value of everything that is not. Nil: a Mac that has never seen Good Side.
@MainActor
private struct Saved {
    let theme: AppTheme, followsSystem: Bool, dayTheme: AppTheme, nightTheme: AppTheme, language: AppLanguage, icon: AppIcon
    let showsInMenuBar: Bool, panel: PanelLayout, closing: CloseAction, playsSounds: Bool, tellsWhenDone: Bool
    let parts: Set<BodyPart>, cover: CoverStyle, backdrop: Backdrop, backdrops: [String], remix: Remix, gif: GIFPlan, mark: Mark, marks: [SavedMark]
    let place: SavingPlace, folder: URL?, ending: String, options: SavingOptions, showsResult: Bool

    init(_ defaults: UserDefaults?) {
        func load<T: Decodable>(_ key: String) -> T? { defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        func flag(_ key: String, _ usual: Bool) -> Bool { defaults?.object(forKey: key) as? Bool ?? usual }
        func choice<T: RawRepresentable>(_ key: String, _ usual: T) -> T where T.RawValue == String { defaults?.string(forKey: key).flatMap(T.init(rawValue:)) ?? usual }
        theme = choice("theme", .night)
        followsSystem = flag("followsSystem", false)
        dayTheme = choice("dayTheme", .light)
        nightTheme = choice("nightTheme", .dark)
        language = choice("language", .system)
        icon = choice("icon", .night)
        showsInMenuBar = flag("menuBar", true)
        panel = load("panel") ?? PanelLayout()
        closing = choice("closing", .dock)
        playsSounds = flag("sounds", true)
        tellsWhenDone = flag("tells", true)
        parts = load("parts") ?? [.face]
        cover = load("cover") ?? CoverStyle()
        backdrop = load("backdrop") ?? Backdrop()
        backdrops = defaults?.stringArray(forKey: "backdrops") ?? []
        remix = load("remix") ?? Remix()
        gif = load("gif") ?? GIFPlan()
        mark = load("mark") ?? Mark()
        marks = load("marks") ?? []
        place = choice("savingPlace", .beside)
        folder = defaults?.string(forKey: "savingFolder").map { URL(fileURLWithPath: $0, isDirectory: true) }
        ending = defaults?.string(forKey: "nameEnding") ?? Settings.usualEnding
        options = load("savingOptions") ?? SavingOptions()
        showsResult = flag("showsResult", false)
    }
}
