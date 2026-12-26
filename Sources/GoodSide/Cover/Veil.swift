// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// What a cover looks like. One look for everything that is covered.
struct CoverStyle: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case fog, pixels, solid, sticker }
    /// How well it hides. In between the user has chosen something else.
    enum Level: CaseIterable { case light, usual, strong }

    var kind = Kind.fog
    /// In percent.
    var strength = 72.0
    /// How softly the edge ends, in percent.
    var softness = 30.0
    /// How large the cover of what was found is, in percent.
    var size = 100.0
    /// For "solid", as 0xRRGGBB.
    var color: UInt32 = 0x000000
    /// For "sticker": one sign.
    var sticker = "❤️"

    mutating func take(_ level: Level) {
        switch level {
        case .light: (strength, softness, size) = (48, 45, 95)
        case .usual: (strength, softness, size) = (72, 30, 100)
        case .strong: (strength, softness, size) = (95, 15, 118)
        }
    }

    var level: Level? {
        Level.allCases.first { level in
            var same = self
            same.take(level)
            return same == self
        }
    }
}

/// Everything that is covered in a file. Work in the background has a copy of its own, so changes in the window do not disturb it.
struct Veil: Equatable {
    struct Cover: Equatable {
        let shape: CoverShape
        let spot: Spot
        /// Words: a sticker on every one of them would be too much.
        var isText = false
    }

    var style = CoverStyle()
    var parts: Set<BodyPart> = []
    /// What was found.
    var tracks: [Track] = []
    /// Which of it stays as it is: the user has said so.
    var spared: Set<Int> = []
    var areas: [Area] = []

    var isEmpty: Bool { !areas.contains(where: \.isOn) && !tracks.contains(where: isCovered) }

    func isCovered(_ track: Track) -> Bool { parts.contains(track.part) && !spared.contains(track.id) }

    /// The covers of one moment of a video, of a photo (0) or of a page.
    func covers(at time: Double) -> [Cover] {
        var faces: [Spot] = [], covers: [Cover] = []
        let hasTorso = parts.contains(.torso)
        for track in tracks where isCovered(track) {
            // Under the cover of the whole torso there is nothing left to cover.
            if hasTorso, BodyPart.inner.contains(track.part) { continue }
            guard let spot = track.spot(at: time) else { continue }
            // Eyes under a covered face need no cover of their own.
            if track.part == .face { faces.append(spot) } else if track.part == .eyes, faces.contains(where: { $0.contains((spot.x, spot.y)) }) { continue }
            let room = track.part.room * style.size / 100
            covers.append(Cover(shape: track.part.shape, spot: spot.scaled(room, room), isText: track.part == .text))
        }
        for area in areas where area.isOn {
            if let spot = area.spot(at: time) { covers.append(Cover(shape: area.shape, spot: area.shape == .whole ? .whole : spot)) }
        }
        return covers
    }
}

/// The sizes of a cover in a picture of a certain size, in its pixels.
struct CoverMeasure {
    let style: CoverStyle
    /// The size of the picture and of the place.
    let picture, place: CGSize

    private var strength: Double { max(0.05, style.strength / 100) }
    /// The same strength looks the same in pictures of any size, and a face that fills the picture is no easier to recognize than a small one.
    private func measure(_ ofPicture: Double, _ ofPlace: Double) -> Double {
        max(ofPicture * Double(picture.width * picture.height).squareRoot(), ofPlace * Double(min(place.width, place.height)))
    }

    /// How far the fog mixes everything.
    var radius: Double { max(2, pow(strength, 1.25) * measure(0.045, 0.16)) }
    /// The side of the squares. A place has three of them across at least, or nothing would be left of its shape.
    var block: Double { max(4, min(Double(min(place.width, place.height)) / 3, strength * measure(0.02, 0.2))) }
    /// The width of the soft edge: half of it lies outside the place.
    var edge: Double { style.softness / 100 * 0.45 * Double(min(place.width, place.height)) }
}
