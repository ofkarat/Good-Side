// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// How the watermark looks. One for all files, whatever their size: everything is counted from the size of the picture.
struct Mark: Codable, Equatable {
    /// What color it has. "auto": white on dark pictures and black on light ones.
    enum Ink: String, Codable, CaseIterable { case auto, white, black, own }
    /// What it does in a video.
    enum Motion: String, Codable, CaseIterable { case still, drift, jump }

    var usesPicture = false
    var text = ""
    var font = MarkFont.system
    /// In percent of the usual size.
    var size = 100.0
    /// In percent.
    var opacity = 22.0
    /// A thin line around the letters, dark on light ones and light on dark ones, in percent: with it they are read on anything.
    var contour = 25.0
    var isPattern = true
    /// Upwards to the right, in degrees.
    var angle = 30.0
    /// The room between the marks of the pattern, in percent.
    var spacing = 100.0
    /// The place of a single mark: 0 is the upper left corner, 8 the lower right one.
    var place = 8
    var ink = Ink.auto
    /// The own color, as 0xRRGGBB.
    var color: UInt32 = 0xF2B8E6
    var motion = Motion.still

    /// The text as it is written: several spaces and empty lines at the ends are of no use.
    var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The styles to begin with. Everything about them is set, only the text and the color stay as they are.
    enum Look: String, CaseIterable { case quiet, strong, corner, signature, middle, walker }

    mutating func take(_ look: Look) {
        (size, spacing, motion, font) = (100, 100, .still, .system)
        switch look {
        // All over the picture: nobody can cut it off.
        case .quiet: (isPattern, opacity, angle, contour) = (true, 22, 30, 25)
        case .strong: (isPattern, opacity, angle, contour, size, spacing) = (true, 42, 30, 40, 125, 65)
        // Small and clear, like the name of a photographer.
        case .corner: (isPattern, opacity, angle, contour, place, size, font) = (false, 85, 0, 35, 8, 135, .rounded)
        case .signature: (isPattern, opacity, angle, contour, place, size, font) = (false, 90, 6, 30, 7, 260, .snell)
        case .middle: (isPattern, opacity, angle, contour, place, size, font) = (false, 30, 30, 20, 4, 430, .avenir)
        // In a video it is somewhere else every few seconds.
        case .walker: (isPattern, opacity, angle, contour, place, size, motion, font) = (false, 65, 0, 35, 7, 150, .jump, .rounded)
        }
    }

    /// Whether this is what "take" would make of it.
    func has(_ look: Look) -> Bool {
        var same = self
        same.take(look)
        return same == self
    }
}

/// Fonts every Mac has.
enum MarkFont: String, Codable, CaseIterable {
    case system, rounded, serif, mono, helvetica, avenir, futura, didot, copperplate, typewriter, impact, snell, marker

    var title: String {
        switch self {
        case .system: return "San Francisco"
        case .rounded: return "SF Rounded"
        case .serif: return "New York"
        case .mono: return "SF Mono"
        case .helvetica: return "Helvetica Neue"
        case .avenir: return "Avenir Next"
        case .futura: return "Futura"
        case .didot: return "Didot"
        case .copperplate: return "Copperplate"
        case .typewriter: return "American Typewriter"
        case .impact: return "Impact"
        case .snell: return "Snell Roundhand"
        case .marker: return "Marker Felt"
        }
    }

    /// Nil: a kind of the system font.
    var fileName: String? {
        switch self {
        case .system, .rounded, .serif, .mono: return nil
        case .helvetica: return "HelveticaNeue-Bold"
        case .avenir: return "AvenirNext-Bold"
        case .futura: return "Futura-Bold"
        case .didot: return "Didot-Bold"
        case .copperplate: return "Copperplate-Bold"
        case .typewriter: return "AmericanTypewriter-Bold"
        case .impact: return "Impact"
        case .snell: return "SnellRoundhand-Bold"
        case .marker: return "MarkerFelt-Wide"
        }
    }
}

/// A style kept under a name.
struct SavedMark: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var mark: Mark
}

/// Where the marks stand in a picture. Plain arithmetic, counted from the lower left corner.
struct MarkPlan {
    let size: CGSize
    /// Of one mark without a turn.
    let piece: CGSize
    let mark: Mark

    /// The height of the letters.
    static func letter(_ size: CGSize, _ mark: Mark) -> CGFloat { 0.025 * (size.width * size.height).squareRoot() * mark.size / 100 }

    private var letter: CGFloat { Self.letter(size, mark) }
    private var turn: CGFloat { mark.angle * .pi / 180 }

    // MARK: A pattern

    /// The steps of the pattern: along a row, and from a row to the next but one, which is the same again.
    var period: CGSize {
        let room = 2.65 * letter * mark.spacing / 100
        return CGSize(width: max(piece.width * 1.05, piece.width + room), height: max(piece.height * 1.25, room) * 2)
    }

    /// The middles of all marks that touch the picture or its surroundings.
    func pattern(margin: CGFloat = 0) -> [CGPoint] {
        let period = period, row = period.height / 2
        guard period.width > 1, row > 1 else { return [] }
        let far = hypot(size.width / 2 + margin, size.height / 2 + margin) + hypot(piece.width, piece.height) / 2
        let rows = Int((far / row).rounded(.up)), columns = Int((far / period.width).rounded(.up)) + 1
        // However small the marks are, there is an end to them.
        guard rows * columns < 60_000 else { return [] }
        let edge = (width: size.width / 2 + margin + hypot(piece.width, piece.height) / 2, height: size.height / 2 + margin + hypot(piece.width, piece.height) / 2)
        var places: [CGPoint] = []
        for number in -rows...rows {
            let start = number % 2 == 0 ? 0 : period.width / 2
            for column in -columns...columns {
                let x = CGFloat(column) * period.width + start, y = CGFloat(number) * row
                let turned = turned(x, y)
                if abs(turned.x) <= edge.width, abs(turned.y) <= edge.height { places.append(CGPoint(x: size.width / 2 + turned.x, y: size.height / 2 + turned.y)) }
            }
        }
        return places
    }

    /// How far the pattern has moved. After a whole period it looks the same, so it never goes farther.
    private func drift(_ time: Double) -> CGPoint {
        let way = letter * 1.2 * CGFloat(time), period = period
        return turned(way.truncatingRemainder(dividingBy: period.width), (way * 0.45).truncatingRemainder(dividingBy: period.height))
    }

    private func turned(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * cos(turn) - y * sin(turn), y: x * sin(turn) + y * cos(turn)) }

    /// Where the pattern is at a moment of a video, and how clearly it is seen.
    func shift(at time: Double) -> (place: CGPoint, strength: CGFloat) {
        switch mark.motion {
        case .still: return (.zero, 1)
        case .drift: return (drift(time), 1)
        case .jump:
            let (number, strength) = Self.turn(at: time)
            return (turned(Self.chance(number * 2 + 1) * period.width, Self.chance(number * 2 + 8) * period.height), strength)
        }
    }

    // MARK: A single mark

    /// The room the mark takes with its turn.
    private var box: CGSize {
        CGSize(width: abs(piece.width * cos(turn)) + abs(piece.height * sin(turn)), height: abs(piece.width * sin(turn)) + abs(piece.height * cos(turn)))
    }

    /// The middle of a mark at a share of the way from the left and from the top, with a margin at every edge.
    private func spot(_ across: CGFloat, _ down: CGFloat) -> CGPoint {
        let margin = 0.035 * min(size.width, size.height)
        func place(_ share: CGFloat, _ own: CGFloat, _ whole: CGFloat) -> CGFloat {
            let least = margin + own / 2, most = whole - margin - own / 2
            // Larger than the picture: in the middle.
            return most <= least ? whole / 2 : least + (most - least) * share
        }
        return CGPoint(x: place(across, box.width, size.width), y: size.height - place(down, box.height, size.height))
    }

    var single: CGPoint { spot(CGFloat(mark.place % 3) / 2, CGFloat(mark.place / 3) / 2) }

    /// Where a single mark is at a moment of a video, and how clearly it is seen.
    func spot(at time: Double) -> (place: CGPoint, strength: CGFloat) {
        switch mark.motion {
        case .still: return (single, 1)
        case .drift:
            // From edge to edge and back, across faster than down, so that it comes by everywhere.
            func way(_ start: CGFloat, _ length: CGFloat, _ speed: CGFloat) -> CGFloat {
                guard length > 1 else { return 0.5 }
                let place = (start + speed * CGFloat(time) / length).truncatingRemainder(dividingBy: 2)
                return place > 1 ? 2 - place : place
            }
            let speed = min(size.width, size.height) * 0.07
            return (spot(way(CGFloat(mark.place % 3) / 2, size.width - box.width, speed), way(CGFloat(mark.place / 3) / 2, size.height - box.height, speed * 0.73)), 1)
        case .jump:
            let (number, strength) = Self.turn(at: time)
            return (number == 0 ? single : spot(Self.chance(number * 2 + 1), Self.chance(number * 2 + 8)), strength)
        }
    }

    static let stay = 4.0

    /// Every few seconds the marks are somewhere else, so that they cannot be cut off or painted over. They go and come softly.
    private static func turn(at time: Double) -> (number: Int, strength: CGFloat) {
        let number = max(0, Int((time / stay).rounded(.down))), passed = time - Double(number) * stay, fade = 0.3
        return (number, CGFloat(max(0, min(1, number == 0 ? 1 : passed / fade, (stay - passed) / fade))))
    }

    /// Looks like chance, but is the same every time: what was seen is what is saved.
    static func chance(_ number: Int) -> CGFloat {
        var bits = UInt32(truncatingIfNeeded: number) &* 374_761_393 &+ 668_265_263
        bits = (bits ^ (bits >> 13)) &* 1_274_126_177
        bits ^= bits >> 16
        return CGFloat(bits) / 4_294_967_296
    }
}
