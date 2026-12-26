// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// The ready-made looks, in the order they are shown in.
enum Effect: String, Codable, CaseIterable, Sendable {
    case none, vivid, warm, cool, drama, golden, cinema, pastel, dream, film, retro, sepia, mono, silver, noir, neon, tape, flare

    /// What it does to the colors. Nil: nothing.
    var colors: ColorRecipe? {
        switch self {
        case .none: return nil
        case .vivid: return ColorRecipe(saturation: 1.12, vibrance: 0.42, contrast: 0.34, light: 0.06)
        case .warm: return ColorRecipe(saturation: 1.05, vibrance: 0.2, contrast: 0.16, light: 0.05, warmth: 0.5, tint: 0.1)
        case .cool: return ColorRecipe(saturation: 1.02, vibrance: 0.18, contrast: 0.2, light: 0.03, warmth: -0.48, tint: -0.05)
        case .drama: return ColorRecipe(saturation: 0.86, vibrance: 0.15, contrast: 0.78, light: -0.12, shadows: .init(-0.01, 0, 0.02))
        case .golden: return ColorRecipe(saturation: 1.08, vibrance: 0.25, contrast: 0.14, light: 0.1, warmth: 0.72, tint: 0.24, fade: 0.03, lights: .init(0.05, 0.02, -0.05))
        case .cinema: return ColorRecipe(saturation: 1.04, vibrance: 0.12, contrast: 0.42, light: -0.03, shadows: .init(-0.05, 0.015, 0.07), lights: .init(0.06, 0.02, -0.06))
        case .pastel: return ColorRecipe(saturation: 0.9, vibrance: 0.14, contrast: -0.26, light: 0.36, tint: 0.14, fade: 0.09, lights: .init(0.03, 0, 0.03))
        case .dream: return ColorRecipe(saturation: 1.06, vibrance: 0.22, contrast: -0.08, light: 0.12, warmth: 0.12, tint: 0.2, fade: 0.05)
        case .film: return ColorRecipe(saturation: 0.88, vibrance: 0.08, contrast: 0.3, warmth: 0.14, fade: 0.08, shadows: .init(0, 0.02, 0.035), lights: .init(0.03, 0.015, -0.03))
        case .retro: return ColorRecipe(saturation: 0.76, contrast: 0.12, light: 0.06, warmth: 0.42, tint: 0.12, fade: 0.12, shadows: .init(0.05, 0.01, 0.05), lights: .init(0.02, 0.01, -0.1))
        case .sepia: return ColorRecipe(contrast: 0.18, light: 0.08, shadows: .init(0.09, 0.02, -0.06), lights: .init(0.14, 0.03, -0.2), gray: .init(0.35, 0.5, 0.15))
        case .mono: return ColorRecipe(contrast: 0.22, light: 0.02, gray: .init(0.33, 0.5, 0.17))
        case .silver: return ColorRecipe(contrast: 0.04, light: 0.14, fade: 0.07, lights: .init(0.01, 0.01, 0.025), gray: .init(0.42, 0.44, 0.14))
        case .noir: return ColorRecipe(contrast: 1, light: -0.16, gray: .init(0.45, 0.42, 0.13))
        case .neon: return ColorRecipe(saturation: 1.28, vibrance: 0.3, contrast: 0.4, light: -0.06, tint: 0.3, shadows: .init(0.05, -0.02, 0.17), lights: .init(0.08, -0.03, 0.05))
        case .tape: return ColorRecipe(saturation: 1.15, contrast: 0.06, light: 0.04, warmth: 0.06, fade: 0.07, shadows: .init(0.02, 0, 0.05))
        case .flare: return ColorRecipe(saturation: 1.02, vibrance: 0.1, contrast: 0.04, light: 0.08, warmth: 0.34, fade: 0.06)
        }
    }

    /// What lies over the picture besides, from 0 to 1.
    var glow: Double { self == .dream ? 0.75 : self == .neon ? 0.4 : self == .golden ? 0.2 : self == .flare ? 0.2 : 0 }
    var shade: Double {
        switch self {
        case .drama, .film: return 0.35
        case .retro, .sepia: return 0.5
        case .noir: return 0.6
        case .cinema, .neon: return 0.3
        case .tape: return 0.25
        default: return 0
        }
    }
    var grain: Double { self == .film ? 0.5 : self == .retro ? 0.35 : self == .noir ? 0.45 : self == .tape ? 0.4 : self == .sepia ? 0.3 : 0 }
}
