// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// What Good Side can find by itself. macOS shows where faces, joints and words are; where everything else is, is worked out from the joints.
enum BodyPart: String, CaseIterable, Codable {
    case face, eyes
    /// Everything from the shoulders to the thighs, along the outline of the body: nothing can be missed.
    case torso
    case feet, breasts, genitals, buttocks
    /// Words and numbers: names, plates, messages.
    case text

    /// The parts that are worked out from the joints of a body.
    static let body: Set<BodyPart> = [.torso, .breasts, .genitals, .buttocks, .feet]
    /// Those of them that lie under the cover of the whole torso.
    static let inner: Set<BodyPart> = [.breasts, .genitals, .buttocks]
    /// Those that are only a place on the body. Where somebody cannot be made out, nobody knows where they are.
    static let places = body.subtracting([.torso])

    var shape: CoverShape {
        switch self {
        case .eyes: return .bar
        case .text: return .box
        case .torso: return .figure
        default: return .oval
        }
    }

    /// How much larger than what was found the cover has to be.
    var room: Double {
        switch self {
        case .face: return 1.2
        case .breasts, .genitals, .buttocks, .feet: return 1.05
        case .torso: return 1
        case .eyes: return 1
        case .text: return 1.12
        }
    }
}

/// Something seen in one picture.
struct Seen: Codable, Equatable {
    var part: BodyPart
    /// From 0 to 1: how sure it is.
    var score: Double
    var spot: Spot
}

/// Everything seen in one frame of a video, in a photo or on a page.
struct SeenFrame: Codable, Equatable {
    var time: Double
    /// Nothing goes on from the frame before: another scene has begun, or another page.
    var isCut = false
    /// What somebody in it has, but where, could not be made out.
    var missed: Set<BodyPart> = []
    var seen: [Seen]
}
