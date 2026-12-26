// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// What makes a new version of an old photo or video. One for all files; only which part of a picture and of a video stays, every file knows by itself.
struct Remix: Codable, Equatable, Sendable {
    var framing = Framing()
    var effect = Effect.none
    /// How much of the effect is seen, in percent.
    var strength = 100.0
    var tuning = Tuning()
    /// How fast a video goes, in percent.
    var speed = 100.0
    var isSilent = false

    var changesColors: Bool { (effect != .none && strength > 0) || tuning != Tuning() }

    /// A surprise: another combination every time, but always one that is good to look at.
    mutating func shuffle(_ chance: (ClosedRange<Int>) -> Int = { Int.random(in: $0) }) {
        let effects = Effect.allCases.filter { $0 != .none && $0 != effect }
        effect = effects[chance(0...effects.count - 1)]
        strength = Double(chance(12...20)) * 5
        framing.isMirrored.toggle()
        framing.zoom = Double(chance(102...112))
        speed = Double(chance(19...21)) * 5
        tuning = Tuning(light: Double(chance(-1...2)) * 4, contrast: Double(chance(-1...2)) * 4, color: Double(chance(-1...3)) * 4, warmth: Double(chance(-3...3)) * 4)
    }
}

/// The usual sliders of a photo editor, from -100 to 100. Zero changes nothing.
struct Tuning: Codable, Equatable, Sendable {
    var light = 0.0, contrast = 0.0, color = 0.0, warmth = 0.0
    /// From 0 on.
    var sharpness = 0.0, shade = 0.0, grain = 0.0

    var changesColors: Bool { light != 0 || contrast != 0 || color != 0 || warmth != 0 }
}

/// The part of a video that goes into the copy, in seconds.
struct Cut: Codable, Equatable, Sendable {
    var start: Double
    var end: Double

    var length: Double { max(0, end - start) }
    static let least = 0.2

    /// The whole video is no cut.
    static func of(_ start: Double, _ end: Double, in length: Double) -> Cut? {
        let from = min(max(0, start), max(0, length - least)), to = max(min(length, end), min(length, from + least))
        return from <= 0.001 && to >= length - 0.001 ? nil : Cut(start: from, end: to)
    }
}
