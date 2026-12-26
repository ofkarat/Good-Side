// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// One face, or another part, on its way through a video.
struct Track: Identifiable, Equatable {
    let id: Int
    let part: BodyPart
    var moments: [Moment]
    var start, end: Double
    let score: Double
    /// The moment it is seen best: large, and whole if possible.
    let best: Moment

    /// "seen": those of the moments when it was really there.
    init(id: Int, part: BodyPart, moments: [Moment], seen: [Moment]? = nil, start: Double, end: Double, score: Double) {
        (self.id, self.part, self.moments, self.start, self.end, self.score) = (id, part, moments, start, end, score)
        // Half a face at the edge says less than a small one that is whole.
        func worth(_ moment: Moment) -> Double { moment.spot.area * pow(moment.spot.seen.area / max(moment.spot.area, 1e-9), 4) }
        best = (seen ?? moments).max { worth($0) < worth($1) }!
    }

    func spot(at time: Double) -> Spot? { time >= start - 0.0005 && time <= end + 0.0005 ? moments.spot(at: time) : nil }
}

/// Puts together what was seen in single frames: which of it is the same thing, and where it is in between.
/// Short gaps are filled, a scene is never crossed, and nothing trembles.
struct TrackBuilder {
    /// The length of the video in seconds; nil: every frame is a photo or a page of its own.
    var length: Double?

    private struct Sighting {
        let time: Double, score: Double, frame: Int
        let spot: Spot
    }

    private struct Path {
        var sightings: [Sighting]
        /// Shares of the picture in a second.
        var across = 0.0, down = 0.0
        var last: Sighting { sightings[sightings.count - 1] }

        func guess(_ time: Double) -> Spot {
            var spot = last.spot
            spot.x += across * (time - last.time)
            spot.y += down * (time - last.time)
            return spot
        }
    }

    /// This sure at least once, and this sure all the time.
    private static let sure = 0.41, least = 0.22

    func tracks(_ frames: [SeenFrame]) -> [Track] {
        var tracks: [Track] = []
        for part in BodyPart.allCases { tracks += self.tracks(of: part, frames, from: tracks.count) }
        return tracks
    }

    private func tracks(of part: BodyPart, _ frames: [SeenFrame], from number: Int) -> [Track] {
        let step = frames.count > 1 ? (frames[frames.count - 1].time - frames[0].time) / Double(frames.count - 1) : 0.1
        let longest = max(1.1, step * 4)
        var open: [Path] = [], over: [Path] = []

        for (index, frame) in frames.enumerated() {
            if frame.isCut || length == nil {
                over += open
                open = []
            }
            var seen = frame.seen.filter { $0.part == part && $0.score >= Self.least }.sorted { $0.score > $1.score }
                .map { Sighting(time: frame.time, score: $0.score, frame: index, spot: $0.spot) }
            // The same place seen twice.
            var place = 0
            while place < seen.count {
                let own = seen[place].spot
                seen = Array(seen[...place]) + seen[(place + 1)...].filter { $0.spot.shares(with: own) <= 0.5 }
                place += 1
            }
            over += open.filter { frame.time - $0.last.time > longest }
            open.removeAll { frame.time - $0.last.time > longest }

            // Which of them goes on which path: the best pairs first.
            var pairs: [(value: Double, path: Int, sighting: Int)] = []
            for (path, before) in open.enumerated() {
                let guess = before.guess(frame.time), passed = frame.time - before.last.time
                for (sighting, new) in seen.enumerated() {
                    let common = max(guess.shares(with: new.spot), before.last.spot.shares(with: new.spot))
                    let across = (guess.x - new.spot.x) / max(guess.width, new.spot.width), down = (guess.y - new.spot.y) / max(guess.height, new.spot.height)
                    let far = (across * across + down * down).squareRoot(), alike = min(guess.area, new.spot.area) / max(guess.area, new.spot.area, 1e-9)
                    if common > 0.12 || (far < 0.75 + min(passed * 4, 1.25) && alike > 0.3) { pairs.append((common * 1.5 - far * 0.6 + alike * 0.3, path, sighting)) }
                }
            }
            var takenPaths: Set<Int> = [], taken: Set<Int> = []
            for pair in pairs.sorted(by: { $0.value > $1.value }) where !takenPaths.contains(pair.path) && !taken.contains(pair.sighting) {
                takenPaths.insert(pair.path)
                taken.insert(pair.sighting)
                let new = seen[pair.sighting], before = open[pair.path].last, passed = max(0.001, new.time - before.time)
                open[pair.path].across = open[pair.path].across * 0.5 + (new.spot.x - before.spot.x) / passed * 0.5
                open[pair.path].down = open[pair.path].down * 0.5 + (new.spot.y - before.spot.y) / passed * 0.5
                open[pair.path].sightings.append(new)
            }
            for (sighting, new) in seen.enumerated() where !taken.contains(sighting) && new.score >= Self.least * 1.15 { open.append(Path(sightings: [new])) }
        }
        over += open

        var tracks: [Track] = []
        for path in over.sorted(by: { ($0.sightings[0].time, $0.sightings[0].spot.x) < ($1.sightings[0].time, $1.sightings[0].spot.x) }) {
            let sightings = path.sightings, count = sightings.count, top = sightings.map(\.score).max()!, mean = sightings.reduce(0) { $0 + $1.score } / Double(count)
            if length == nil {
                guard top >= Self.sure else { continue }
                let time = sightings[0].time
                tracks.append(Track(id: number + tracks.count, part: part, moments: [Moment(time: time, spot: sightings[0].spot)], start: time, end: time, score: top))
            } else {
                // Once is chance, unless it is very sure. Many times half sure is sure.
                guard (top >= Self.sure && (count >= 2 || top >= Self.sure + 0.12 || frames.count < 4)) || (count >= 6 && mean >= Self.sure * 0.75) else { continue }
                let lead = min(0.45, longest / 2), (start, end) = reach(sightings, frames, lead: lead)
                let seen = Self.steady(sightings)
                tracks.append(Track(id: number + tracks.count, part: part, moments: Self.led(seen, start, end, lead), seen: seen, start: start, end: end, score: top))
            }
        }
        return tracks
    }

    /// The cover comes a little earlier and stays a little longer, but never into another scene.
    private func reach(_ sightings: [Sighting], _ frames: [SeenFrame], lead: Double) -> (Double, Double) {
        let first = sightings[0], last = sightings[sightings.count - 1]
        // What comes in or goes out over the edge of the picture is there longer than it can be told what it is.
        let before = first.spot.isCut ? lead * 2.5 : lead, after = last.spot.isCut ? lead * 2.5 : lead
        var start = first.time, end = last.time, index = first.frame
        while index > 0, !frames[index].isCut, start > first.time - before {
            index -= 1
            start = frames[index].time
        }
        // Between two frames that were looked at there are others, and the first of them may belong to the new scene already.
        if index == 0 { start = 0 } else if frames[index].isCut { start = frames[index - 1].time + 0.001 }
        index = last.frame + 1
        while end < last.time + after {
            // After the last look the video goes on for a moment.
            guard index < frames.count else {
                end = max(end, length ?? end) + 1
                break
            }
            if frames[index].isCut {
                end = frames[index].time - 0.001
                break
            }
            end = frames[index].time
            index += 1
        }
        return (max(0, start), end)
    }

    /// Before it was seen for the first time, and after the last time, it may have gone the same way, or it stood: the cover is large enough for both.
    private static func led(_ moments: [Moment], _ start: Double, _ end: Double, _ lead: Double) -> [Moment] {
        func beyond(_ edge: Moment, _ inner: Moment?, _ time: Double) -> [Moment] {
            guard let inner, abs(edge.time - time) > 0.001 else { return [] }
            let share = (time - edge.time) / (edge.time - inner.time)
            var gone = edge.spot
            gone.x += (edge.spot.x - inner.spot.x) * share
            gone.y += (edge.spot.y - inner.spot.y) * share
            // Trembling is no way.
            guard abs(gone.x - edge.spot.x) > edge.spot.width * 0.15 || abs(gone.y - edge.spot.y) > edge.spot.height * 0.15 else { return [] }
            return [Moment(time: time, spot: edge.spot.together(gone))]
        }
        let first = moments[0], last = moments[moments.count - 1]
        return beyond(first, moments.first { $0.time > first.time + 0.15 }, max(start, first.time - lead)) + moments + beyond(last, moments.last { $0.time < last.time - 0.15 }, min(end, last.time + lead))
    }

    /// Smooth, but not late: every place is the middle of what is around it in both directions. The size follows the largest neighbor,
    /// so that nothing looks out from under the cover.
    private static func steady(_ all: [Sighting]) -> [Moment] {
        guard all.count > 2 else { return all.map { Moment(time: $0.time, spot: $0.spot) } }
        func largest(_ index: Int, _ side: KeyPath<Spot, Double>) -> Double {
            [index - 1, index, index + 1].reduce(0) { largest, near in all.indices.contains(near) ? max(largest, all[near].spot[keyPath: side] * (near == index ? 1 : 0.97)) : largest }
        }
        let widths = all.indices.map { largest($0, \.width) }, heights = all.indices.map { largest($0, \.height) }
        return all.indices.map { index in
            var sum = 0.0, x = 0.0, y = 0.0, sine = 0.0, cosine = 0.0, size = 0.0, width = 0.0, height = 0.0
            // How far away the nearest neighbor is: the looks do not come evenly.
            let near = min(index > 0 ? all[index].time - all[index - 1].time : .infinity, index < all.count - 1 ? all[index + 1].time - all[index].time : .infinity)
            let places = max(0.05, near * 0.7), sizes = max(0.16, near * 1.8)
            // As many on the one side as on the other, or it would lag behind at the ends.
            let reach = min(6, index, all.count - 1 - index)
            for other in index - reach...index + reach {
                let far = all[other].time - all[index].time, spot = all[other].spot
                let weight = exp(-far * far / (2 * places * places)), heavy = exp(-far * far / (2 * sizes * sizes))
                sum += weight
                x += spot.x * weight
                y += spot.y * weight
                // A bar turned by 180 degrees is the same bar, so the angles are counted twice.
                sine += sin(spot.turn * .pi / 90) * weight
                cosine += cos(spot.turn * .pi / 90) * weight
                size += heavy
                width += widths[other] * heavy
                height += heights[other] * heavy
            }
            return Moment(time: all[index].time, spot: Spot(x: x / sum, y: y / sum, width: width / size, height: height / size, turn: atan2(sine, cosine) * 90 / .pi))
        }
    }
}
