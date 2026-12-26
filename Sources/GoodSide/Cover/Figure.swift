// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreGraphics
import Vision

/// A person as macOS sees one: where the joints are, in pixels from the upper left corner of the picture.
struct Figure: Equatable {
    enum Joint: CaseIterable {
        case nose, leftEye, rightEye, leftEar, rightEar, leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist, leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle
    }

    struct Place: Equatable {
        var point: CGPoint
        /// From 0 to 1.
        var trust: Double
    }

    /// Where the front of the body looks: to the right, down, and at the viewer, each from -1 to 1.
    struct Front: Equatable { var across, down, near: Double }

    var joints: [Joint: Place]
    var front: Front?
    /// Some of the joints are known only from a look into the depth: they are less exact.
    var isRough = false

    /// Nil: not seen, or hardly.
    func point(_ joint: Joint) -> CGPoint? { joints[joint].flatMap { $0.trust >= Self.least ? $0.point : nil } }

    private static let least = 0.2

    /// The joints that count, taken together.
    var trust: Double { joints.values.reduce(0) { $0 + $1.trust } }

    var hasShoulders: Bool { point(.leftShoulder) != nil || point(.rightShoulder) != nil }
    var hasHips: Bool { point(.leftHip) != nil || point(.rightHip) != nil }
    /// Enough to work with.
    var isWhole: Bool { hasShoulders && hasHips }

    /// Around all joints that are seen well.
    var box: CGRect {
        let points = joints.values.filter { $0.trust >= Self.least }.map(\.point)
        guard let first = points.first else { return .null }
        return points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    func moved(_ across: CGFloat, _ down: CGFloat) -> Figure {
        var other = self
        other.joints = joints.mapValues { Place(point: CGPoint(x: $0.point.x + across, y: $0.point.y + down), trust: $0.trust) }
        return other
    }

    // MARK: Looking

    private static let names: [VNHumanBodyPoseObservation.JointName: Joint] = [
        .nose: .nose, .leftEye: .leftEye, .rightEye: .rightEye, .leftEar: .leftEar, .rightEar: .rightEar, .leftShoulder: .leftShoulder, .rightShoulder: .rightShoulder, .leftElbow: .leftElbow, .rightElbow: .rightElbow,
        .leftWrist: .leftWrist, .rightWrist: .rightWrist, .leftHip: .leftHip, .rightHip: .rightHip, .leftKnee: .leftKnee, .rightKnee: .rightKnee, .leftAnkle: .leftAnkle, .rightAnkle: .rightAnkle,
    ]
    private static let deepNames: [VNHumanBodyPose3DObservation.JointName: Joint] = [
        .leftShoulder: .leftShoulder, .rightShoulder: .rightShoulder, .leftElbow: .leftElbow, .rightElbow: .rightElbow, .leftWrist: .leftWrist, .rightWrist: .rightWrist,
        .leftHip: .leftHip, .rightHip: .rightHip, .leftKnee: .leftKnee, .rightKnee: .rightKnee, .leftAnkle: .leftAnkle, .rightAnkle: .rightAnkle,
    ]

    /// Everybody in the picture, looked at as if it were turned. People lie and stand on their heads, and Vision knows them best upright.
    static func find(in image: CGImage, _ turn: Searcher.Turn = .none) throws -> [Figure] {
        let request = VNDetectHumanBodyPoseRequest()
        try VNImageRequestHandler(cgImage: image, orientation: turn.orientation, options: [:]).perform([request])
        return (request.results ?? []).compactMap { person in
            guard let points = try? person.recognizedPoints(.all) else { return nil }
            var joints: [Joint: Place] = [:]
            for (name, point) in points where point.confidence > 0.05 {
                guard let joint = names[name] else { continue }
                // Vision counts from the lower left corner of the turned picture.
                let place = turn.back(Spot(x: point.location.x, y: 1 - point.location.y, width: 0, height: 0))
                joints[joint] = Place(point: CGPoint(x: place.x * Double(image.width), y: place.y * Double(image.height)), trust: Double(point.confidence))
            }
            let figure = Figure(joints: joints)
            return figure.trust > 1.2 ? figure.withFaintHips() : nil
        }
    }

    /// Hips that are hardly seen, behind a table or at the edge of the picture, count when they are where hips have to be.
    private func withFaintHips() -> Figure {
        guard hasShoulders, !hasHips, let map = BodyMap(self) else { return self }
        var other = self
        for joint in [Joint.leftHip, .rightHip] {
            guard let hip = joints[joint], hip.trust > 0.08 else { continue }
            let way = CGVector(dx: hip.point.x - map.middle.x, dy: hip.point.y - map.middle.y)
            let along = -(way.dx * map.up.dx + way.dy * map.up.dy) / map.size, aside = abs(way.dx * map.left.dx + way.dy * map.left.dy) / map.size
            if (0.65...1.3).contains(along), aside < 0.45 { other.joints[joint]?.trust = Self.least }
        }
        return other
    }

    /// The person who is seen best, looked at in depth. It takes longer and is less exact, but it tells which way somebody faces,
    /// and it also makes out people who are bent double.
    static func deep(in image: CGImage) throws -> Figure? {
        let request = VNDetectHumanBodyPose3DRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let person = request.results?.first else { return nil }
        var joints: [Joint: Place] = [:]
        for (name, joint) in deepNames {
            guard let point = try? person.pointInImage(name) else { continue }
            joints[joint] = Place(point: CGPoint(x: point.location.x * Double(image.width), y: (1 - point.location.y) * Double(image.height)), trust: 0.3)
        }
        // The columns say where the left side, the head and the front of the body are as seen from the camera.
        let way = person.cameraOriginMatrix.columns.2
        guard joints.count > 6 else { return nil }
        let figure = Figure(joints: joints, front: Front(across: Double(way.x), down: -Double(way.y), near: Double(way.z)), isRough: true)
        return BodyMap(figure)?.isOdd ?? true ? nil : figure
    }

    // MARK: Putting together

    /// How far apart two figures are, in shares of the larger one: the middle of all joints both of them have. Nil: too few.
    func distance(to other: Figure) -> Double? {
        let both = Joint.allCases.compactMap { joint -> CGFloat? in
            guard let one = point(joint), let two = other.point(joint) else { return nil }
            return hypot(one.x - two.x, one.y - two.y)
        }.sorted()
        guard both.count > 1 else { return nil }
        let size = max(hypot(box.width, box.height), hypot(other.box.width, other.box.height), 1)
        return Double(both[both.count / 2] / size)
    }

    /// The same person seen several times counts once; what one look has missed comes from another.
    static func single(_ all: [Figure]) -> [Figure] {
        var kept: [Figure] = []
        for new in all.sorted(by: { $0.trust > $1.trust }) {
            if let old = kept.firstIndex(where: { $0.distance(to: new).map { $0 < 0.28 } ?? false }) {
                for (joint, place) in new.joints where place.trust > 0.35 && (kept[old].joints[joint]?.trust ?? 0) < least { kept[old].joints[joint] = place }
            } else {
                // Half a person inside a whole one is nobody else.
                let box = new.box, middle = CGPoint(x: box.midX, y: box.midY)
                if !kept.contains(where: { $0.box.contains(middle) && new.trust < 0.75 * $0.trust }) { kept.append(new) }
            }
        }
        return kept
    }

    /// The look into the depth has seen the same person, in the same size.
    func agrees(with deep: Figure) -> Bool {
        let both = Joint.allCases.compactMap { joint in point(joint).flatMap { one in deep.point(joint).map { (one, $0) } } }
        func spread(_ points: [CGPoint]) -> CGFloat { points.flatMap { one in points.map { hypot(one.x - $0.x, one.y - $0.y) } }.max() ?? 0 }
        let own = spread(both.map(\.0)), other = spread(both.map(\.1)), far = both.map { hypot($0.x - $1.x, $0.y - $1.y) }.sorted()
        return both.count > 1 && own > 1 && (0.6...1.6).contains(other / own) && far[far.count / 2] < 0.35 * own
    }

    /// Takes over what the look into the depth has seen of the same person: the way the body faces, and the shoulders or hips if they are missing.
    mutating func complete(with deep: Figure) {
        front = deep.front
        guard !isWhole else { return }
        var other = self
        for joint in [Joint.leftShoulder, .rightShoulder, .leftHip, .rightHip] where point(joint) == nil { other.joints[joint] = deep.joints[joint] }
        other.isRough = true
        if BodyMap(other)?.isOdd == false { self = other }
    }
}
