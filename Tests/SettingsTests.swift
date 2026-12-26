// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

@MainActor func settingsTests() async {
    let name = "com.ofkarat.goodside.tests.settings", defaults = UserDefaults(suiteName: name)!

    await test("the first launch: faces are looked for, the originals are safe, nothing surprising happens") {
        defaults.removePersistentDomain(forName: name)
        let settings = Settings(defaults: defaults)
        equal(settings.theme, .night); equal(settings.icon, .night); equal(settings.language, .system); expect(!settings.followsSystem)
        expect(settings.showsInMenuBar); equal(settings.panel, PanelLayout()); expect(settings.isWindowOpen); expect(!settings.hasSaidWhereItIs)
        equal(settings.closing, .dock); equal(CloseAction.allCases, [.dock, .menuBar, .quit]); equal(Page.allCases, [.blur, .ground, .remix, .gif, .mark, .saving, .general, .menu, .support, .about]); equal(Page.settings, .general)
        expect(settings.playsSounds); expect(settings.tellsWhenDone)
        equal(settings.parts, [.face]); equal(settings.cover, CoverStyle()); equal(settings.backdrop, Backdrop()); expect(settings.backdrops.isEmpty); equal(settings.remix, Remix()); expect(settings.remix.framing.isUsual && !settings.remix.changesColors); equal(settings.gif, GIFPlan())
        equal(settings.mark, Mark()); expect(settings.marks.isEmpty)
        equal(settings.place, .beside); equal(settings.ending, "-good"); equal(settings.options, SavingOptions()); expect(settings.options.removesInfo && !settings.options.locksPages); expect(!settings.showsResult)
    }
    await test("what is chosen is there again after the next launch") {
        defaults.removePersistentDomain(forName: name)
        let settings = Settings(defaults: defaults)
        settings.theme = .darkroom; settings.icon = .fog; settings.showsInMenuBar = false; settings.isWindowOpen = false; settings.closing = .quit; settings.playsSounds = false
        settings.parts = [.eyes, .text]; settings.backdrop.scene = .neon; settings.backdrops = ["/tmp/wheel.mov"]; settings.remix.effect = .film; settings.remix.framing.margin = .fog; settings.gif.way = .both; settings.cover.kind = .pixels; settings.panel.choose(.full); settings.panel.move(from: 0, to: 2)
        settings.mark.text = "KARAT"; settings.mark.motion = .drift; settings.marks = [SavedMark(name: "Mine", mark: settings.mark)]
        settings.place = .folder; settings.folder = URL(fileURLWithPath: "/tmp", isDirectory: true); settings.ending = ""; settings.options.photoFormat = .heic
        let again = Settings(defaults: defaults)
        equal(again.theme, .darkroom); equal(again.icon, .fog); expect(!again.showsInMenuBar); expect(!again.isWindowOpen); equal(again.closing, .quit); expect(!again.playsSounds)
        equal(again.parts, [.eyes, .text]); equal(again.backdrop, settings.backdrop); equal(again.backdrops, ["/tmp/wheel.mov"]); equal(again.remix, settings.remix); equal(again.gif, settings.gif); equal(again.cover.kind, .pixels); equal(again.panel, settings.panel)
        equal(again.mark, settings.mark); equal(again.marks, settings.marks)
        equal(again.place, .folder); equal(again.folder?.path, "/tmp"); equal(again.ending, "", "no ending is a choice too"); equal(again.options.photoFormat, .heic)
        defaults.set("neon", forKey: "theme"); defaults.set(Data("?".utf8), forKey: "mark"); defaults.set(Data(#"["face","tail"]"#.utf8), forKey: "parts")
        let odd = Settings(defaults: defaults)
        equal(odd.theme, .night, "unknown words are of no harm"); equal(odd.mark, Mark()); equal(odd.parts, [.face])
        defaults.removePersistentDomain(forName: name)
    }
    await test("the red button without the icon in the menu bar: the note says that the app stays in the Dock") {
        defer { Loc.apply(.system) }
        for language in AppLanguage.all {
            Loc.apply(language)
            for action in CloseAction.allCases { equal(action.note(hasIcon: false) == action.note(hasIcon: true), action != .menuBar, "\(language.rawValue), \(action)") }
        }
    }
    await test("the icon in the Dock comes and goes with the window, or stays") {
        @MainActor func isNeeded(_ hasWindow: Bool, _ inMenuBar: Bool, _ closing: CloseAction) -> Bool { DockIcon.isNeeded(hasWindow: hasWindow, showsInMenuBar: inMenuBar, closing: closing) }
        expect(isNeeded(true, true, .menuBar)); expect(isNeeded(true, false, .menuBar))
        expect(!isNeeded(false, true, .menuBar)); expect(isNeeded(false, true, .dock)); expect(isNeeded(false, false, .menuBar), "the only way back")
    }
    await test("the sound begins and ends in silence and is not too loud") {
        let samples = Sounds.samples(), peak = samples.map(abs).max() ?? 0
        expect((0.4...0.75).contains(peak), "\(peak)"); equal(samples[0], 0); equal(samples.last ?? 1, 0); expect(samples.count < 60_000)
        expect(zip(samples, samples.dropFirst()).allSatisfy { abs($0 - $1) < 0.2 }, "no clicks")
    }

    /// Everything that can be chosen, one entry for each published property.
    @MainActor func choices(_ s: Settings) -> [Choice] {
        ([s.theme, s.followsSystem, s.dayTheme, s.nightTheme, s.language, s.icon, s.showsInMenuBar, s.panel, s.closing, s.playsSounds, s.tellsWhenDone,
          s.parts, s.cover, s.backdrop, s.backdrops, s.remix, s.gif, s.mark, s.marks, s.place, s.folder, s.ending, s.options, s.showsResult] as [any Equatable]).map(Choice.init)
    }
    /// One change of each kind that is more than a matter of taste.
    let changes: [@MainActor (Settings) -> Void] = [
        { $0.language = .de }, { $0.showsInMenuBar = false }, { $0.panel.choose(.quick) }, { $0.closing = .quit }, { $0.playsSounds = false }, { $0.tellsWhenDone = false }, { $0.parts = [.feet] }, { $0.cover.strength = 20 }, { $0.backdrop.kind = .scene }, { $0.backdrops = ["/tmp/wheel.mov"] }, { $0.remix.effect = .noir }, { $0.gif.side = 320 },
        { $0.mark.text = "KARAT" }, { $0.marks = [SavedMark(name: "Mine", mark: Mark())] }, { $0.place = .ask }, { $0.folder = URL(fileURLWithPath: "/tmp", isDirectory: true) }, { $0.ending = "-mine" }, { $0.options.savesSpace = true }, { $0.showsResult = true }]
    let taste: [@MainActor (Settings) -> Void] = [{ $0.theme = .fog }, { $0.followsSystem = true }, { $0.dayTheme = .fog }, { $0.nightTheme = .darkroom }, { $0.icon = .fog }, { $0.panel.theme = "light" }]

    await test("reset: every choice is as on the first day, the picture of the watermark is gone, and whether the window is open is no choice") {
        defaults.removePersistentDomain(forName: name)
        let s = Settings(defaults: defaults), usual = choices(s), updates = UpdateController(defaults: defaults, installer: nil), library = Library(settings: s, notices: Notices())
        // The look of macOS is no choice; everything else is in the list.
        equal(Mirror(reflecting: s).children.filter { $0.label?.hasPrefix("_") == true }.count, usual.count + 1)
        for change in changes + taste { change(s) }
        library.takeLogo(try write([drawn(50, 50) { $0.fill(CGRect(x: 0, y: 0, width: 50, height: 50)) }], "reset.png", .png))
        s.hasSaidWhereItIs = true; s.isWindowOpen = false; updates.isAutomatic = false; defaults.set("{{1, 2}, {3, 4}}", forKey: "window")
        for (one, other) in zip(choices(s), usual) { expect(one != other, "not changed by the test: \(one)") }

        FactoryReset.run(s, updates, library, defaults: defaults)
        equal(choices(s), usual); expect(updates.isAutomatic && !s.hasSaidWhereItIs && !s.isWindowOpen && Logo.image == nil && !library.hasMark); equal(Loc.code, Loc.resolve(.system), "the language too")
        for key in Settings.names + ["window"] { expect(defaults.object(forKey: key) == nil, "\(key) is still saved") }
        equal(choices(Settings(defaults: defaults)), usual, "after the next launch as well")
        defaults.removePersistentDomain(forName: name)
    }
    await test("reset: there is something to do only after a change; a theme, an icon and the way the window stands are none") {
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let s = Settings(defaults: defaults), updates = UpdateController(defaults: defaults, installer: nil), library = Library(settings: s, notices: Notices())
        @MainActor func isNeeded() -> Bool { FactoryReset.isNeeded(s, updates, opensAtLogin: false) }
        expect(!isNeeded(), "on the first day")
        for (index, change) in taste.enumerated() { change(s); expect(!isNeeded(), "taste \(index)"); s.reset() }
        for (index, change) in changes.enumerated() { change(s); expect(isNeeded(), "change \(index)"); s.reset(); expect(!isNeeded(), "after the reset of change \(index)") }
        library.takeLogo(try write([drawn(50, 50) { $0.fill(CGRect(x: 0, y: 0, width: 50, height: 50)) }], "again.png", .png)); s.reset()
        expect(isNeeded(), "the picture of the watermark"); library.removeLogo(); expect(!isNeeded())
        expect(FactoryReset.isNeeded(s, updates, opensAtLogin: true))
        updates.isAutomatic = false
        expect(isNeeded(), "the daily check")
    }
    await test("every name the settings are saved under is known to the reset") {
        let code = try String(contentsOf: repository.appendingPathComponent("Sources/GoodSide/Core/Settings.swift"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: "@Published var [^\n]*?(?:forKey: |store\\([a-zA-Z]+, )\"([^\"]+)\"\\)")
        let written = Set(pattern.matches(in: code, range: NSRange(code.startIndex..., in: code)).map { String(code[Range($0.range(at: 1), in: code)!]) })
        equal(written.union(["saidWhereItIs"]), Set(Settings.names)); equal(Settings.names.count, Set(Settings.names).count)
    }
}

private struct Choice: Equatable {
    let value: any Equatable

    static func == (one: Choice, other: Choice) -> Bool {
        func isSame<Value: Equatable>(_ value: Value) -> Bool { value == other.value as? Value }
        return isSame(one.value)
    }
}
