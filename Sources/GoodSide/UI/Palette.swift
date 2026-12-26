// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// A color as numbers, so that the tests can work out the contrast.
struct Tone: Equatable {
    var hex: UInt32
    var alpha: Double

    init(_ hex: UInt32, _ alpha: Double = 1) {
        self.hex = hex
        self.alpha = alpha
    }

    var parts: [Double] { [Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255] }
    var color: Color { Color(.sRGB, red: parts[0], green: parts[1], blue: parts[2], opacity: alpha) }
    var native: NSColor { NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: alpha) }

    /// This tone laid over an opaque one.
    func over(_ base: Tone) -> Tone {
        let mixed = zip(parts, base.parts).map { (own: Double, under: Double) -> UInt32 in
            let part: Double = own * alpha + under * (1 - alpha)
            return UInt32((part * 255).rounded())
        }
        return Tone(mixed[0] << 16 | mixed[1] << 8 | mixed[2])
    }
}

/// The colors of a theme. Every text is readable on what lies under it: at least 4.5:1.
struct Palette: Equatable {
    let look: AppTheme
    /// "Increase contrast" in the settings of macOS.
    let increased: Bool
    /// "Reduce transparency" in the settings of macOS.
    let opaque: Bool

    init(_ look: AppTheme, increased: Bool = false, opaque: Bool = false) {
        self.look = look
        self.increased = increased
        self.opaque = opaque
    }

    private func pick<T>(_ night: T, _ light: T, _ dark: T, _ fog: T, _ darkroom: T) -> T {
        switch look {
        case .night: return night
        case .light: return light
        case .dark: return dark
        case .fog: return fog
        case .darkroom: return darkroom
        }
    }

    // MARK: Surfaces

    /// From top to bottom.
    var window: [Tone] {
        pick([Tone(0x0C0B24), Tone(0x17113A), Tone(0x24154A)], [Tone(0xF9F8FD), Tone(0xF0EEF7)], [Tone(0x1C1C1E)], [Tone(0xEDF1F1), Tone(0xD9E1E2)],
             [Tone(0x170405), Tone(0x25090A), Tone(0x300D0C)])
    }

    /// The lightest the picture in the background may make the window: clouds of stars, hills or a red lamp.
    var scenery: Tone? { opaque ? nil : pick(Tone(0xB57BE8, increased ? 0.08 : 0.18), nil, nil, Tone(0x5E7F86, increased ? 0.05 : 0.13), Tone(0xFF5A3C, increased ? 0.06 : 0.14)) }

    var card: Tone {
        pick(opaque ? Tone(0x2A2151) : Tone(0xFFFFFF, 0.075), Tone(0xFFFFFF), Tone(0x2A2A2D), opaque ? Tone(0xF8FAFA) : Tone(0xFFFFFF, 0.6), opaque ? Tone(0x3C1513) : Tone(0xFFE9E2, 0.065))
    }
    var line: Tone {
        increased ? pick(Tone(0xFFFFFF, 0.6), Tone(0x000000, 0.5), Tone(0xFFFFFF, 0.55), Tone(0x10292E, 0.6), Tone(0xFFFFFF, 0.6))
                  : pick(Tone(0xFFFFFF, 0.13), Tone(0x2A1A5E, 0.1), Tone(0xFFFFFF, 0.09), Tone(0x23474F, 0.15), Tone(0xFFE9E2, 0.13))
    }
    /// The menu on the side, over the window.
    var sidebar: Tone { pick(Tone(0x000000, opaque ? 0 : 0.16), Tone(0x2A1A5E, 0.03), Tone(0xFFFFFF, 0.03), Tone(0x23474F, 0.06), Tone(0x000000, opaque ? 0 : 0.18)) }
    /// Sheets and the bar with the buttons.
    var panel: Tone { pick(Tone(0x231B47), Tone(0xFFFFFF), Tone(0x2A2A2D), Tone(0xF6F9F9), Tone(0x331110)) }
    /// Around the picture that is being worked on: quiet, so that its colors are seen as they are.
    var desk: Tone { pick(Tone(0x07061A, opaque ? 1 : 0.55), Tone(0xE5E3EE), Tone(0x121214), Tone(0xC9D3D5), Tone(0x0E0303, opaque ? 1 : 0.6)) }

    /// Where there is no way back.
    var red: Tone { Tone(0xD0342C) }
    var onRed: Tone { Tone(0xFFFFFF) }
    var redCard: Tone { opaque && look.isDark ? Tone(0xD0342C, 0.3).over(panel) : Tone(0xD0342C, look.isDark ? 0.3 : 0.1) }
    var redLine: Tone { look.isDark ? Tone(0xFF7F75, increased ? 0.9 : 0.45) : Tone(0xD0342C, increased ? 0.9 : 0.35) }

    // MARK: Texts

    var text: Tone { pick(Tone(0xFFFFFF), Tone(0x221D33), Tone(0xF5F5F7), Tone(0x1B2A2E), Tone(0xFFF3EE)) }
    var secondary: Tone {
        increased ? pick(Tone(0xEFE8FB), Tone(0x3B354C), Tone(0xD4D4DA), Tone(0x2A3B40), Tone(0xF6DDD5)) : pick(Tone(0xD9CDF0), Tone(0x5D566F), Tone(0xA9A9B0), Tone(0x3F5156), Tone(0xE6BFB4))
    }
    var accent: Tone { pick(Tone(0xF5B9E8), Tone(0x6A3FC4), Tone(0xD6B4FF), Tone(0x1C5560), Tone(0xFFA98A)) }

    // MARK: Controls

    /// What is switched on or chosen, from top to bottom, and what is written on it.
    var on: [Tone] {
        pick([Tone(0xFAD0F0), Tone(0xD49CF2)], [Tone(0x7A50D6), Tone(0x5D36B8)], [Tone(0xE2C8FF), Tone(0xB78DF2)], [Tone(0x2C7480), Tone(0x1F5A65)], [Tone(0xFFB899), Tone(0xF07F5A)])
    }
    var onFill: LinearGradient { LinearGradient(colors: on.colors, startPoint: .top, endPoint: .bottom) }
    var onText: Tone { pick(Tone(0x26103F), Tone(0xFFFFFF), Tone(0x1F1036), Tone(0xFFFFFF), Tone(0x2C0904)) }

    var field: Tone { pick(opaque ? Tone(0x15102F) : Tone(0x080618, 0.42), Tone(0xF1EFF8), Tone(0x3A3A3E), Tone(0xFFFFFF, 0.75), opaque ? Tone(0x210A09) : Tone(0x100202, 0.42)) }
    var button: Tone { pick(opaque ? Tone(0x392D69) : Tone(0xFFFFFF, 0.1), Tone(0xEDEAF6), Tone(0x3A3A3E), Tone(0x23474F, 0.1), opaque ? Tone(0x4D1E1B) : Tone(0xFFE9E2, 0.1)) }
    var buttonHover: Tone { pick(opaque ? Tone(0x44367B) : Tone(0xFFFFFF, 0.15), Tone(0xE3DFF0), Tone(0x434348), Tone(0x23474F, 0.15), opaque ? Tone(0x5A2622) : Tone(0xFFE9E2, 0.15)) }
    var buttonPressed: Tone { pick(opaque ? Tone(0x2F2558) : Tone(0xFFFFFF, 0.05), Tone(0xD9D4EA), Tone(0x303034), Tone(0x23474F, 0.2), opaque ? Tone(0x421916) : Tone(0xFFE9E2, 0.05)) }

    var track: Tone { pick(opaque ? Tone(0x1E1740) : Tone(0xFFFFFF, 0.08), Tone(0xE7E4F1), Tone(0x2F2F33), Tone(0x23474F, 0.12), opaque ? Tone(0x2C0F0E) : Tone(0xFFE9E2, 0.08)) }
    var trackSelected: Tone { pick(Tone(0x6A4BB8), Tone(0xFFFFFF), Tone(0x5A5A60), Tone(0xFFFFFF), Tone(0x8A3A2C)) }

    /// The switch that is off.
    var switchOff: Tone { pick(opaque ? Tone(0x55468F) : Tone(0xFFFFFF, 0.18), Tone(0xCFC9DF), Tone(0x4A4A50), Tone(0x23474F, 0.25), opaque ? Tone(0x6E302A) : Tone(0xFFE9E2, 0.18)) }
}

extension Array where Element == Tone {
    var colors: [Color] { map(\.color) }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(.night)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
