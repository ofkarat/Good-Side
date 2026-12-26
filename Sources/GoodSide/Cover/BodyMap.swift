// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreGraphics

/// Works out from the joints of a body where its parts are. Everything is counted in lengths of the torso, from the shoulders to the hips:
/// bodies differ in size much more than in their proportions.
struct BodyMap {
    /// The length of the torso, as if it were seen from the side it is longest from.
    let size: CGFloat
    /// From the hips to the head, and to where the left side is when somebody faces the viewer. One long each.
    let up, left: CGVector
    /// 1: seen from the front, -1: from behind, 0: from the side.
    let front: Double
    /// To which side the body faces when it is seen from the side: 1 is "left". Between them: nobody knows.
    let side: Double
    /// Front or back is a guess: neither a face nor a good look has told.
    let isDoubtful: Bool

    private let figure: Figure
    private let shoulders, hips: CGPoint?
    /// How long the torso looks, in its own lengths: less than one when it points at the viewer.
    private let length: CGFloat

    /// How long the bones are, in lengths of the torso.
    private static let bones: [(Figure.Joint, Figure.Joint, CGFloat)] = [
        (.leftHip, .leftKnee, 0.84), (.rightHip, .rightKnee, 0.84), (.leftKnee, .leftAnkle, 0.85), (.rightKnee, .rightAnkle, 0.85),
        (.leftShoulder, .leftElbow, 0.6), (.rightShoulder, .rightElbow, 0.6), (.leftElbow, .leftWrist, 0.53), (.rightElbow, .rightWrist, 0.53), (.leftEar, .rightEar, 0.35),
    ]
    private static let shoulderWidth: CGFloat = 0.66, hipWidth: CGFloat = 0.43

    /// "most": nobody whose place is this large can have a longer torso.
    init?(_ figure: Figure, most: CGFloat = .infinity) {
        self.figure = figure
        func point(_ joint: Figure.Joint) -> CGPoint? { figure.point(joint) }
        let shoulders = Self.middle(point(.leftShoulder), point(.rightShoulder)), hips = Self.middle(point(.leftHip), point(.rightHip))
        guard shoulders != nil || hips != nil else { return nil }
        (self.shoulders, self.hips) = (shoulders, hips)

        // A bone never looks longer than it is, so the longest one says most about the size.
        var core: [CGFloat] = []
        if let one = point(.leftShoulder), let two = point(.rightShoulder) { core.append(0.97 * one.far(two) / Self.shoulderWidth) }
        if let one = point(.leftHip), let two = point(.rightHip) { core.append(0.9 * one.far(two) / Self.hipWidth) }
        if let shoulders, let hips { core.append(shoulders.far(hips)) }
        var limbs = Self.bones.compactMap { one, two, length in point(one).flatMap { one in point(two).map { one.far($0) / length } } }
        if let nose = point(.nose), let shoulders { limbs.append(nose.far(shoulders) / 0.46) }
        limbs.sort()
        // An arm that is stretched out to the camera is larger than the rest.
        let limb = limbs.isEmpty ? 0 : limbs[limbs.count * 2 / 3] * (shoulders != nil && hips != nil ? 0.8 : 0.95)
        // One bone that is much longer than all others belongs to somebody else.
        let sizes = (core + limbs).sorted(), second = sizes.count > 1 ? sizes[sizes.count - 2] : .infinity
        let size = min(max(core.max() ?? 0, limb), second * 1.5, most)
        guard size > 1 else { return nil }
        self.size = size

        let face = [Figure.Joint.nose, .leftEye, .rightEye, .leftEar, .rightEar].compactMap(point)
        let head = face.isEmpty ? nil : CGPoint(x: face.reduce(0) { $0 + $1.x } / CGFloat(face.count), y: face.reduce(0) { $0 + $1.y } / CGFloat(face.count))
        var way: CGVector?
        if let shoulders, let hips, hips.far(shoulders) > 0.25 * size { way = hips.way(shoulders) }
        if way == nil, let shoulders, let head { way = shoulders.way(head) }
        if way == nil, let hips, let knees = Self.middle(point(.leftKnee), point(.rightKnee)) { way = knees.way(hips) }
        if way == nil, let shoulders, let hips { way = hips.way(shoulders) }
        guard let up = way?.short else { return nil }
        self.up = up
        let left = CGVector(dx: -up.dy, dy: up.dx)
        self.left = left
        if let shoulders, let hips { length = min(shoulders.far(hips) / size, 1.1) } else { length = 1 }

        // From behind the left shoulder is on the other side. Raised arms bring the shoulders together, so the wider pair counts.
        func width(_ one: Figure.Joint, _ two: Figure.Joint, _ whole: CGFloat) -> Double? {
            point(one).flatMap { one in point(two).map { Double(min(max($0.way(one).along(left) / (whole * size), -1), 1)) } }
        }
        let widths = [width(.leftShoulder, .rightShoulder, Self.shoulderWidth), width(.leftHip, .rightHip, Self.hipWidth)].compactMap { $0 }
        var front = widths.max { abs($0) < abs($1) } ?? 0
        if let near = figure.front?.near { front = figure.isRough ? near : abs(front) < 0.6 ? (front + near) / 2 : front }
        self.front = front

        // The nose is ahead of the ears. When the face looks at the viewer it says nothing about the body, and the depth has to tell.
        var turned = 0.0
        if let nose = point(.nose), let ears = Self.middle(point(.leftEar), point(.rightEar)) { turned = Double(ears.way(nose).along(left) / (0.2 * size)) }
        if abs(turned) > 0.45 {
            side = turned > 0 ? 1 : -1
        } else if let deep = figure.front {
            side = min(max(turned * 0.5 + deep.across * left.dx + deep.down * left.dy, -1), 1)
        } else {
            side = turned
        }
        isDoubtful = head == nil && figure.isRough
    }

    private static func middle(_ one: CGPoint?, _ two: CGPoint?) -> CGPoint? {
        guard let one, let two else { return one ?? two }
        return CGPoint(x: (one.x + two.x) / 2, y: (one.y + two.y) / 2)
    }

    /// The way somebody faces cannot be told from the joints alone: a look into the depth is worth its time.
    var needsDepth: Bool { !figure.isWhole || (abs(front) < 0.75 && abs(side) < 0.45) }

    // MARK: The parts

    /// Every wanted part with its place in a picture of this size.
    func parts(_ wanted: Set<BodyPart>, in picture: CGSize) -> [Seen] {
        var found: [Seen] = []
        let turn = atan2(left.dy, left.dx) * 180 / .pi, score = figure.isRough ? 0.55 : 0.7
        /// "across" and "down" lead from a joint to the middle of the part, "wide" and "high" are its half sides.
        func add(_ part: BodyPart, _ from: CGPoint, _ across: CGFloat, _ down: CGFloat, _ wide: CGFloat, _ high: CGFloat) {
            guard wanted.contains(part) else { return }
            let more: CGFloat = figure.isRough ? 1.15 : 1
            let x = from.x + (left.dx * across - up.dx * down) * size, y = from.y + (left.dy * across - up.dy * down) * size
            let spot = Spot(x: x / picture.width, y: y / picture.height, width: 2 * wide * more * size / picture.width, height: 2 * high * more * size / picture.height, turn: turn)
            // Beyond the edge of the picture there is nothing to cover.
            if spot.seen.area > 0 { found.append(Seen(part: part, score: score, spot: spot)) }
        }
        // How much of the body is seen from the side.
        let aside = CGFloat((1 - front * front).squareRoot() * side), torso = max(length, 0.45), high = 0.215 * max(length, 0.65)
        // From the neck to the middle of the thighs, with arms and all: the outline of the body does the rest.
        if let shoulders { add(.torso, shoulders, 0, 0.66 * max(length, 0.6), 0.92, 0.62 * max(length, 0.6) + 0.26) } else if let hips { add(.torso, hips, 0, -0.34, 0.92, 0.88) }
        if let shoulders, front > -0.4 || isDoubtful {
            if abs(front) > 0.5 {
                for side in [1.0, -1.0] { add(.breasts, shoulders, side * 0.2 * abs(front) + 0.15 * aside, 0.32 * torso, 0.205, high) }
            } else {
                add(.breasts, shoulders, 0.13 * aside, 0.32 * torso, 0.33, high + 0.015)
            }
        }
        if let hips {
            add(.genitals, hips, 0.12 * aside, 0.15, 0.21, 0.22)
            if front < 0.35 || isDoubtful { add(.buttocks, hips, -0.15 * aside, 0.13, abs(front) > 0.5 ? 0.4 : 0.33, abs(front) > 0.5 ? 0.27 : 0.3) }
        }
        if wanted.contains(.feet) {
            for (hip, knee, ankle) in [(Figure.Joint.leftHip, Figure.Joint.leftKnee, Figure.Joint.leftAnkle), (.rightHip, .rightKnee, .rightAnkle)] {
                guard let ankle = figure.point(ankle) else { continue }
                let middle = foot(figure.point(hip), figure.point(knee), ankle, aside), side = 0.56 * size
                let spot = Spot(x: middle.x / picture.width, y: middle.y / picture.height, width: side / picture.width, height: side / picture.height)
                if spot.seen.area > 0 { found.append(Seen(part: .feet, score: score, spot: spot)) }
            }
        }
        return found
    }

    /// Seen straight from the front or from behind, a torso cannot look short: the look into the depth was wrong.
    var isOdd: Bool { figure.isRough && abs(front) > 0.85 && length < 0.55 }

    /// What the user has to look at too: a guess, or something that must be in the picture, but its joints are not seen.
    func missed(in picture: CGSize) -> Set<BodyPart> {
        if figure.isRough { return BodyPart.places }
        func isInside(_ joint: CGPoint, _ way: CGFloat) -> Bool {
            let place = CGPoint(x: joint.x + up.dx * size * way, y: joint.y + up.dy * size * way)
            return place.x > 0 && place.y > 0 && place.x < picture.width && place.y < picture.height
        }
        if hips == nil, let shoulders, isInside(shoulders, -0.9) { return [.genitals, .buttocks] }
        if shoulders == nil, let hips, isInside(hips, 0.7) { return [.breasts] }
        return []
    }

    /// A foot goes on from the leg, and its toes point where the knee does.
    private func foot(_ hip: CGPoint?, _ knee: CGPoint?, _ ankle: CGPoint, _ aside: CGFloat) -> CGPoint {
        var along = CGVector(dx: -up.dx, dy: -up.dy), toes = CGVector(dx: left.dx * aside, dy: left.dy * aside)
        if let knee, let way = knee.far(ankle) > 0.1 * size ? knee.way(ankle).short : nil {
            along = way
            if let hip {
                let across = CGVector(dx: -way.dy, dy: way.dx), middle = CGPoint(x: (hip.x + ankle.x) / 2, y: (hip.y + ankle.y) / 2)
                let bend = middle.way(knee).along(across) / (0.2 * size)
                if abs(bend) > 0.35 {
                    let share = min(max(bend, -1), 1)
                    toes = CGVector(dx: across.dx * share, dy: across.dy * share)
                }
            }
        }
        return CGPoint(x: ankle.x + (along.dx * 0.12 + toes.dx * 0.16) * size, y: ankle.y + (along.dy * 0.12 + toes.dy * 0.16) * size)
    }

    // MARK: The face

    /// The middle of what is known of the body, in pixels.
    var middle: CGPoint { Self.middle(shoulders, hips) ?? .zero }

    /// A face nobody has found as a face, in profile or far away, with its place in a picture of this size. Nil: it does not look at the viewer.
    func face(in picture: CGSize) -> Searcher.Face? {
        func sure(_ joint: Figure.Joint) -> CGPoint? { figure.joints[joint].flatMap { $0.trust > 0.5 ? $0.point : nil } }
        let eyes = [sure(.leftEye), sure(.rightEye)].compactMap { $0 }
        guard let nose = sure(.nose), let first = eyes.first, let last = eyes.last else { return nil }
        let eye = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2), marks = [nose] + eyes + [sure(.leftEar), sure(.rightEar)].compactMap { $0 }
        let spread = marks.flatMap { one in marks.map { one.far($0) } }.max() ?? 0, width = max(0.3 * size, 1.05 * spread)
        let middle = CGPoint(x: (eye.x + nose.x) / 2, y: (eye.y + nose.y) / 2)
        let up = (shoulders.flatMap { $0.far(middle) > 0.2 * size ? $0.way(middle).short : nil }) ?? nose.way(eye).short ?? self.up
        var turn = atan2(up.dx, -up.dy) * 180 / .pi
        if turn > 90 { turn -= 180 } else if turn < -90 { turn += 180 }
        func spot(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ turn: Double = 0) -> Spot {
            Spot(x: x / picture.width, y: y / picture.height, width: width / picture.width, height: height / picture.height, turn: turn)
        }
        return Searcher.Face(score: 0.6, box: spot(middle.x - up.dx * width * 0.2, middle.y - up.dy * width * 0.2, width, width), up: up,
                             eyes: spot(eye.x, eye.y, max(first.far(last) + width * 0.42, width * 0.5), width * 0.22, turn))
    }
}

private extension CGPoint {
    func far(_ other: CGPoint) -> CGFloat { hypot(other.x - x, other.y - y) }
    func way(_ other: CGPoint) -> CGVector { CGVector(dx: other.x - x, dy: other.y - y) }
}

private extension CGVector {
    /// The same way, one long. Nil: no way at all.
    var short: CGVector? {
        let length = hypot(dx, dy)
        return length > 0 ? CGVector(dx: dx / length, dy: dy / length) : nil
    }

    func along(_ other: CGVector) -> CGFloat { dx * other.dx + dy * other.dy }
}
