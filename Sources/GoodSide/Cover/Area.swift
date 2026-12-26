// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// A place in a picture. The middle and the size are shares of the width and the height, counted from the upper left corner,
/// so that the same place suits a picture of any size.
struct Spot: Codable, Equatable {
    var x, y, width, height: Double
    /// Clockwise, in degrees.
    var turn = 0.0

    var left: Double { x - width / 2 }
    var top: Double { y - height / 2 }

    init(x: Double, y: Double, width: Double, height: Double, turn: Double = 0) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.turn = turn
    }

    init(left: Double, top: Double, width: Double, height: Double, turn: Double = 0) {
        self.init(x: left + width / 2, y: top + height / 2, width: width, height: height, turn: turn)
    }

    static let whole = Spot(x: 0.5, y: 0.5, width: 1, height: 1)

    /// Between this place and another one.
    func toward(_ other: Spot, _ share: Double) -> Spot {
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
        // The shorter way round: a bar turned by 180 degrees is the same bar.
        var turned = other.turn - turn
        if turned > 90 { turned -= 180 } else if turned < -90 { turned += 180 }
        return Spot(x: between(x, other.x), y: between(y, other.y), width: between(width, other.width), height: between(height, other.height), turn: turn + turned * share)
    }

    func scaled(_ across: Double, _ down: Double) -> Spot { Spot(x: x, y: y, width: width * across, height: height * down, turn: turn) }

    func contains(_ point: (x: Double, y: Double)) -> Bool { abs(point.x - x) < width / 2 && abs(point.y - y) < height / 2 }

    /// The area of what both places have in common.
    private func common(_ other: Spot) -> Double {
        max(0, min(left + width, other.left + other.width) - max(left, other.left)) * max(0, min(top + height, other.top + other.height) - max(top, other.top))
    }

    /// How much of both places is common, from 0 to 1.
    func shares(with other: Spot) -> Double {
        let common = common(other)
        return common / max(area + other.area - common, 1e-9)
    }

    /// Both mean the same thing: much of them is common, or one of them lies in the other. What is beyond the edge of the picture does not count.
    func isAbout(_ other: Spot) -> Bool {
        let one = seen, two = other.seen, common = one.common(two)
        return common > 0 && (common > 0.45 * (one.area + two.area - common) || common > 0.82 * min(one.area, two.area))
    }

    /// The edge of the picture cuts through it.
    var isCut: Bool { min(left, top) < 0.005 || max(left + width, top + height) > 0.995 }

    /// What of it is in the picture.
    var seen: Spot {
        let x = min(max(left, 0), 1), y = min(max(top, 0), 1)
        return Spot(left: x, top: y, width: max(0, min(left + width, 1) - x), height: max(0, min(top + height, 1) - y))
    }

    var area: Double { width * height }

    /// The smallest place that holds both.
    func together(_ other: Spot) -> Spot {
        let x = min(left, other.left), y = min(top, other.top)
        return Spot(left: x, top: y, width: max(left + width, other.left + other.width) - x, height: max(top + height, other.top + other.height) - y, turn: turn)
    }
}

/// Where something is at a moment: seconds of a video, or a page of a document.
struct Moment: Codable, Equatable {
    var time: Double
    var spot: Spot
}

extension Array where Element == Moment {
    /// The place at any time; before the first moment and after the last one it stays.
    func spot(at time: Double) -> Spot? {
        guard let first, let last else { return nil }
        if time <= first.time { return first.spot }
        if time >= last.time { return last.spot }
        var low = 0, high = count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if self[middle].time <= time { low = middle } else { high = middle }
        }
        let before = self[low], after = self[high]
        return before.spot.toward(after.spot, (time - before.time) / Swift.max(after.time - before.time, 1e-6))
    }
}

/// "figure": a box, but in it only the people.
enum CoverShape: String, Codable { case oval, box, bar, whole, figure }

/// A place the user has covered by hand.
struct Area: Identifiable, Codable, Equatable {
    var id = UUID()
    var shape: CoverShape
    /// One moment: it never moves. Many: it follows something.
    var moments: [Moment]
    /// Nil: from the beginning, to the end.
    var start: Double?
    var end: Double?
    var isOn = true

    init(shape: CoverShape, spot: Spot, start: Double? = nil, end: Double? = nil) {
        self.shape = shape
        moments = [Moment(time: start ?? 0, spot: spot)]
        self.start = start
        self.end = end
    }

    var moves: Bool { moments.count > 1 }

    func isShown(at time: Double) -> Bool { time >= (start ?? -.infinity) - 0.0005 && time <= (end ?? .infinity) + 0.0005 }
    func spot(at time: Double) -> Spot? { isShown(at: time) ? moments.spot(at: time) : nil }

    /// The user has put it elsewhere. What follows something is corrected around this moment only, and the farther from it, the less.
    mutating func put(_ spot: Spot, at time: Double, reach: Double = 0.6) {
        guard moves, let old = moments.spot(at: time) else {
            moments = [Moment(time: moments.first?.time ?? time, spot: spot)]
            return
        }
        for index in moments.indices {
            let far = abs(moments[index].time - time)
            guard far < reach else { continue }
            let share = 0.5 + 0.5 * cos(far / reach * .pi)
            moments[index].spot.x += (spot.x - old.x) * share
            moments[index].spot.y += (spot.y - old.y) * share
            moments[index].spot.width *= 1 + (spot.width / max(old.width, 1e-6) - 1) * share
            moments[index].spot.height *= 1 + (spot.height / max(old.height, 1e-6) - 1) * share
        }
        let place = moments.firstIndex { $0.time >= time - 0.0005 } ?? moments.count
        if place < moments.count, abs(moments[place].time - time) <= 0.0005 { moments[place].spot = spot } else { moments.insert(Moment(time: time, spot: spot), at: place) }
    }

    /// What was found by following: it takes the place of everything known about the same time.
    mutating func take(_ path: [Moment]) {
        guard let first = path.first, let last = path.last else { return }
        moments = moments.filter { moves && ($0.time < first.time || $0.time > last.time) } + path
        moments.sort { $0.time < $1.time }
    }
}
