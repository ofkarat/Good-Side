// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreVideo
import Vision

/// Follows whatever is under a cover through a video, in both directions.
struct Follower {
    struct Path: Equatable {
        var moments: [Moment]
        /// Where it was lost, on the way forwards and backwards.
        var lostAfter: Double?
        var lostBefore: Double?
    }

    let file: VideoFile

    private static let side = 720.0

    /// "from" and "to": the part of the video the cover is meant for.
    func follow(_ spot: Spot, at time: Double, from start: Double, to end: Double, progress: (Double) -> Void) throws -> Path {
        let whole = max(end - start, 0.01)
        var ahead = Walk(spot, time), back = Walk(spot, time)
        try file.frames(from: time, to: end, side: Self.side) { buffer, now in
            guard try ahead.go(buffer, now, file.turn) else { return false }
            progress(min(1, (now - time) / whole))
            return true
        }
        // Backwards there is no way to read a video: short pieces are read forwards and gone through from their end.
        var edge = time
        while edge > start + 0.001, !back.isLost {
            let from = max(start, edge - 1)
            var piece: [(CVPixelBuffer, Double)] = []
            // The very first piece also holds the frame everything begins with.
            try file.frames(from: from, to: edge + (edge == time ? 0.05 : 0), side: Self.side) { buffer, now in
                if now < edge - 0.0005 || edge == time { piece.append((buffer, now)) }
                return true
            }
            for (buffer, now) in piece.reversed() { if try !back.go(buffer, now, file.turn) { break } }
            edge = from
            progress(min(1, (end - time + time - from) / whole))
        }
        let moments = back.moments.reversed().filter { $0.time < time - 0.0005 } + [Moment(time: time, spot: spot)] + ahead.moments.filter { $0.time > time + 0.0005 }
        return Path(moments: Self.steady(moments), lostAfter: ahead.isLost ? ahead.last : nil, lostBefore: back.isLost ? back.last : nil)
    }

    /// One direction.
    private struct Walk {
        private let handler = VNSequenceRequestHandler()
        private let request: VNTrackObjectRequest
        private var misses = 0
        private var spot: Spot
        private(set) var moments: [Moment] = []
        private(set) var last: Double
        private(set) var isLost = false

        init(_ spot: Spot, _ time: Double) {
            // Vision takes only places inside the picture, and counts from its lower left corner.
            let box = CGRect(x: spot.left, y: 1 - spot.top - spot.height, width: spot.width, height: spot.height).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            request = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: box.isNull ? CGRect(x: 0.45, y: 0.45, width: 0.1, height: 0.1) : box))
            request.trackingLevel = .accurate
            self.spot = spot
            last = time
        }

        /// False: it is lost.
        mutating func go(_ buffer: CVPixelBuffer, _ time: Double, _ turn: CGImagePropertyOrientation) throws -> Bool {
            try handler.perform([request], on: buffer, orientation: turn)
            if let found = request.results?.first as? VNDetectedObjectObservation {
                request.inputObservation = found
                let box = found.boundingBox, new = Spot(x: box.midX, y: 1 - box.midY, width: box.width, height: box.height, turn: spot.turn)
                let growth = (new.width * new.height) / max(spot.width * spot.height, 1e-9)
                // Nothing grows by half between two frames.
                if found.confidence > 0.3, moments.isEmpty || (0.6...1.6).contains(growth) {
                    misses = 0
                    spot = new
                    last = time
                    moments.append(Moment(time: time, spot: new))
                    return true
                }
            }
            misses += 1
            isLost = misses >= 8
            return !isLost
        }
    }

    /// Takes the trembling away: every place is the middle of itself and its neighbors.
    static func steady(_ moments: [Moment]) -> [Moment] {
        moments.indices.map { index in
            let before = moments[max(index - 1, 0)].spot, own = moments[index].spot, after = moments[min(index + 1, moments.count - 1)].spot
            func middle(_ side: KeyPath<Spot, Double>) -> Double { before[keyPath: side] * 0.25 + own[keyPath: side] * 0.5 + after[keyPath: side] * 0.25 }
            return Moment(time: moments[index].time, spot: Spot(x: middle(\.x), y: middle(\.y), width: middle(\.width), height: middle(\.height), turn: own.turn))
        }
    }
}
