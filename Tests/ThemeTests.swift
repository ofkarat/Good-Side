// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

@MainActor func themeTests() async {
    func light(_ tone: Tone) -> Double {
        let linear = tone.parts.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
    func contrast(_ a: Tone, _ b: Tone) -> Double {
        let pair = [light(a), light(b)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    await test("every text: a contrast of 4.5 to 1 at least") {
        for look in AppTheme.allCases {
            for (increased, opaque) in [(false, false), (true, false), (false, true), (true, true)] {
                let p = Palette(look, increased: increased, opaque: opaque)
                @MainActor func check(_ text: Tone, _ under: Tone, _ what: String) {
                    let value = contrast(text, under)
                    expect(value >= 4.5, "\(look) \(increased) \(opaque), \(what): \(String(format: "%.2f", value))")
                }
                for step in 0...20 {
                    // The window at this height, where the picture behind it is the lightest and where there is none.
                    let height = Double(step) / 20, place = height * Double(p.window.count - 1), above = min(Int(place), max(p.window.count - 2, 0))
                    var window = p.window[above]
                    if p.window.count > 1 { window = Tone(p.window[above + 1].hex, place - Double(above)).over(window) }
                    for window in [window, p.scenery?.over(window)].compactMap({ $0 }) { for (surface, name) in [(window, "window"), (p.card.over(window), "card")] {
                        for (text, kind) in [(p.text, "text"), (p.secondary, "secondary"), (p.accent, "accent")] {
                            check(text, surface, "\(kind) on the \(name)")
                            // The secondary text on a button means "unavailable".
                            if text != p.secondary { check(text, p.button.over(surface), "\(kind) on a button on the \(name)") }
                        }
                        for (button, state) in [(p.buttonHover, "under the pointer"), (p.buttonPressed, "pressed")] { check(p.text, button.over(surface), "a button \(state) on the \(name)") }
                        check(p.text, p.field.over(surface), "a field")
                        let track = p.track.over(surface)
                        check(p.secondary, track, "a switch on the \(name)")
                        check(p.text, p.trackSelected.over(track), "its chosen half")
                    } }
                }
                for window in p.window {
                    let menu = p.sidebar.over(window)
                    check(p.text, menu, "the menu of the settings"); check(p.secondary, menu, "the version in it")
                    for tone in [p.button, p.buttonPressed] { check(p.text, tone.over(menu), "its item under the pointer") }
                }
                check(p.text, p.field.over(p.panel), "an address")
                for tone in [p.buttonHover, p.buttonPressed] {
                    check(p.text, tone.over(p.panel), "a row of the networks")
                }
                check(p.secondary, p.button.over(p.panel), "the coins of a network")
                for text in [p.text, p.secondary, p.accent] {
                    check(text, p.panel, "a panel")
                    if text != p.secondary { check(text, p.button.over(p.panel), "a button on a panel") }
                }
                for tone in p.on { check(p.onText, tone, "what is switched on") }
                check(p.onRed, p.red, "the red button")
                for window in p.window { for text in [p.text, p.secondary] { check(text, p.redCard.over(window), "the red card") } }
            }
        }
    }
    await test("five themes and five icons in the same order, and the Dock knows every icon and listens to this app") {
        equal(AppTheme.allCases.map(\.rawValue), ["night", "light", "dark", "fog", "darkroom"])
        equal(AppIcon.allCases.map(\.rawValue), ["night", "paper", "graphite", "fog", "darkroom"])
        let plugin = try String(contentsOf: repository.appendingPathComponent("PlugIns/DockTile/DockTile.m"), encoding: .utf8)
        for icon in AppIcon.allCases where icon != .night { expect(plugin.contains("@\"\(icon.rawValue)\": @\"\(icon.rawValue.prefix(1).uppercased() + icon.rawValue.dropFirst())\""), icon.rawValue) }
        let info = try String(contentsOf: repository.appendingPathComponent("Resources/Info.plist"), encoding: .utf8), own = "com.ofkarat.goodside"
        expect(info.contains("<string>\(own)</string>")); expect(plugin.contains("CFSTR(\"\(own)\")")); expect(plugin.contains("addObserverForName:@\"\(DockIcon.changed.rawValue)\""))
        let bundle = try PropertyListSerialization.propertyList(from: Data(contentsOf: repository.appendingPathComponent("PlugIns/DockTile/Info.plist")), format: nil) as? [String: Any]
        expect((bundle?["NSPrincipalClass"] as? String).map { plugin.contains("@implementation \($0) {") } == true, "the class the Dock looks for is there"); equal(bundle?["CFBundleIdentifier"] as? String, own + ".docktile")
    }
    await test("the icons and the signs are in the app") {
        for icon in AppIcon.allCases { expect(AppImages.icon(icon).size.width > 0, icon.rawValue) }
        for sign in ["telegram", "instagram"] { expect(AppImages.sign(sign).size.width > 0, sign) }
        let symbols = try quoted(after: "systemName: |\\bsymbol\\(|symbol: |\\bsign\\(|\\bstep\\(|\\badding\\(|\\bround\\(").union(Page.allCases.map(\.symbol))
            .union(["checkmark", "doc.on.doc", "checkmark.circle.fill", "exclamationmark.circle.fill", "exclamationmark.triangle", "play.fill", "pause.fill", "eye", "eye.slash", "photo", "film", "doc.text", "circle", "rectangle", "rectangle.inset.filled"])
        expect(symbols.count > 25, "\(symbols.count) symbols")
        for symbol in symbols {
            expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, symbol)
        }
    }
    await test("the license is in the app") {
        expect(LicenseView.text.hasPrefix("Copyright © 2026 Karat"))
        expect(LicenseView.text.contains("PolyForm Strict License 1.0.0"))
    }
}
