// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import VideoToolbox
import Vision

/// Looks for faces, for parts of the body and for words. Everything happens on this Mac.
struct Searcher {
    /// Faces are looked for in any case. The rest takes longer, so it is looked for only when it is wanted.
    struct Wish: Equatable {
        var body = false, text = false

        init(body: Bool = false, text: Bool = false) { (self.body, self.text) = (body, text) }
        init(_ parts: Set<BodyPart>) { self.init(body: !parts.isDisjoint(with: BodyPart.body), text: parts.contains(.text)) }

        /// Whoever has looked for this has looked for the other too.
        func holds(_ other: Wish) -> Bool { (body || !other.body) && (text || !other.text) }
        func and(_ other: Wish) -> Wish { Wish(body: body || other.body, text: text || other.text) }
    }

    let wish: Wish

    /// Between two looks into a video, in seconds. Where little moves, every second look is enough.
    static let step = 0.1

    // MARK: Photos and pages

    func look(at picture: CIImage, time: Double = 0) throws -> SeenFrame {
        guard let image = Picture.drawn(Picture.reduced(picture, to: 2400)) else { throw WorkFailure.unreadable }
        // The larger the picture, the smaller the things that can be told in it.
        let parts = [(Part.halves, 600), (Part.thirds, 1200), (Part.quarters, 1800)].flatMap { max(image.width, image.height) >= $0.1 ? $0.0 : [] }
        var faces: [Face] = [], close: [Face] = [], mirrored: [Face] = [], figures: [Figure] = [], words: [Seen] = [], memory = Memory()
        try Self.atOnce([
            { faces = try self.faces(image) }, { mirrored = try self.faces(image, isMirrored: true) }, { close = try closer(image, parts) },
            { figures = try Figure.find(in: image) }, { words = try texts(image) },
        ])
        let people = try self.people(image, figures, &memory, most: 8)
        faces = Face.single(faces + close, mirrored: mirrored)
        faces += people.faces(besides: faces)
        return SeenFrame(time: time, isCut: true, missed: people.missed, seen: Self.seen(faces) + people.parts + people.bodies(under: faces, isWanted: wish.body) + words)
    }

    /// Looks that do not depend on one another go on at the same time. What they find comes in the order of the looks.
    /// Figures are the exception: when Vision looks for several of them at once, its answer is a little different every time.
    private static func atOnce<Found>(_ looks: [() throws -> [Found]]) throws -> [Found] {
        var found = [Result<[Found], Error>](repeating: .success([]), count: looks.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: looks.count) { number in
            let own = autoreleasepool { Result { try looks[number]() } }
            lock.withLock { found[number] = own }
        }
        return try found.flatMap { try $0.get() }
    }

    private static func atOnce(_ looks: [() throws -> Void]) throws {
        let _: [Never] = try atOnce(looks.map { look in { try look(); return [] } })
    }

    /// A part of a picture. Vision overlooks faces that are smaller than a twentieth of what it is shown, so for them it is shown less.
    struct Part {
        /// The upper left corner and the size, as shares of the picture.
        let x, y, width, height: Double

        static let halves = parts(2, 0.6), thirds = parts(3, 0.4), quarters = parts(4, 0.28)

        /// They lie over each other a little, so that whatever one of them cuts through is whole in another.
        private static func parts(_ count: Int, _ share: Double) -> [Part] {
            let step = (1 - share) / Double(count - 1)
            return (0..<count * count).map { Part(x: Double($0 % count) * step, y: Double($0 / count) * step, width: share, height: share) }
        }

        /// A square around a face, so large that nobody gets out of it from one look to the next.
        static func around(_ face: Spot, in picture: CGSize) -> Part {
            let side = min(5 * max(face.width * picture.width, face.height * picture.height), picture.width, picture.height)
            let width = side / picture.width, height = side / picture.height
            return Part(x: min(max(0, face.x - width / 2), 1 - width), y: min(max(0, face.y - height / 2), 1 - height), width: width, height: height)
        }

        func of(_ image: CGImage) -> CGImage? {
            image.cropping(to: CGRect(x: x * Double(image.width), y: y * Double(image.height), width: width * Double(image.width), height: height * Double(image.height)))
        }

        /// From a place in the part to the same place in the whole picture.
        func whole(_ spot: Spot) -> Spot { Spot(x: x + spot.x * width, y: y + spot.y * height, width: spot.width * width, height: spot.height * height, turn: spot.turn) }

        func whole(_ face: Face) -> Face { Face(score: face.score, box: whole(face.box), up: face.up, eyes: whole(face.eyes)) }

        /// And back again.
        func own(_ spot: Spot) -> Spot { Spot(x: (spot.x - x) / width, y: (spot.y - y) / height, width: spot.width / width, height: spot.height / height, turn: spot.turn) }

        /// Its own edges cut through the place. Those of the picture may.
        func cuts(_ spot: Spot) -> Bool {
            let edge = 0.005
            return (x > edge && spot.left < edge) || (y > edge && spot.top < edge) || (x + width < 1 - edge && spot.left + spot.width > 1 - edge) || (y + height < 1 - edge && spot.top + spot.height > 1 - edge)
        }
    }

    private func closer(_ image: CGImage, _ parts: [Part]) throws -> [Face] {
        try Self.atOnce(parts.map { part in
            {
                guard let own = part.of(image) else { return [] }
                return try self.faces(own).filter { !part.cuts($0.box) }.map(part.whole)
            }
        })
    }

    /// Looks for known faces where they were.
    private func again(_ image: CGImage, _ known: [Face]) throws -> [Face] {
        var faces: [Face] = [], waiting = known[...]
        while !waiting.isEmpty {
            faces += try together(image, waiting.prefix(9).map { Part.around($0.box, in: CGSize(width: image.width, height: image.height)) })
            waiting = waiting.dropFirst(9)
        }
        return faces
    }

    /// Several small parts lie side by side on one sheet, so one look is enough for all of them.
    private func together(_ image: CGImage, _ parts: [Part]) throws -> [Face] {
        let columns = Int(Double(parts.count).squareRoot().rounded(.up)), cell = 320, side = columns * cell
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return [] }
        context.interpolationQuality = .medium
        for (number, part) in parts.enumerated() {
            guard let own = part.of(image) else { continue }
            // Core Graphics counts from the lower left corner.
            context.draw(own, in: CGRect(x: number % columns * cell, y: side - (number / columns + 1) * cell, width: cell, height: cell))
        }
        guard let sheet = context.makeImage() else { return [] }
        let share = 1 / Double(columns)
        var found: [Face] = []
        for face in try faces(sheet) {
            let column = min(max(Int(face.box.x / share), 0), columns - 1), row = min(max(Int(face.box.y / share), 0), columns - 1), number = row * columns + column
            guard number < parts.count else { continue }
            let place = Part(x: Double(column) * share, y: Double(row) * share, width: share, height: share), box = place.own(face.box)
            if !box.isCut { found.append(parts[number].whole(Face(score: face.score, box: box, up: face.up, eyes: place.own(face.eyes)))) }
        }
        return found
    }

    // MARK: Videos

    /// "progress" also brings what was seen, so that the first covers appear while the search goes on.
    func look(through file: VideoFile, progress: (Double, SeenFrame) -> Void) throws -> [SeenFrame] {
        var frames: [SeenFrame] = [], next = 0.0, before: [Int] = [], scene = Scene()
        try file.frames(from: 0, to: file.length + 1, side: 1920) { buffer, time in
            guard time >= next - 0.002 else { return true }
            guard let image = Self.upright(buffer, file.turn) else { return true }
            let small = Self.small(image), isCut = before.isEmpty || Self.differs(small, from: before)
            if isCut { scene = Scene() }
            before = small
            let seen = try look(at: image, small, &scene), step = scene.isSlow ? 2 * Self.step : Self.step
            let frame = SeenFrame(time: time, isCut: isCut, missed: scene.missed, seen: seen)
            next = max(next + step, time + step / 2)
            frames.append(frame)
            progress(min(1, time / max(file.length, 0.01)), frame)
            return true
        }
        return frames
    }

    /// A photo that moves is a short video: ten looks at its frames make a second.
    func look(through photo: PhotoFile, progress: (Double) -> Void) throws -> [SeenFrame] {
        var before: [Int] = []
        return try (0..<photo.frames).map { number in
            try Task.checkCancellation()
            guard let picture = photo.picture(of: number) else { throw WorkFailure.unreadable }
            var frame = try look(at: picture, time: Double(number) * Self.step)
            let small = Picture.drawn(Picture.reduced(picture, to: 200)).map(Self.small) ?? []
            frame.isCut = photo.hasPages || before.isEmpty || Self.differs(small, from: before)
            before = small
            progress(Double(number + 1) / Double(photo.frames))
            return frame
        }
    }

    /// What is known about a scene while the search goes through it.
    private struct Scene {
        /// The last picture that was really looked at, what was seen in it, and how often this has been the answer since.
        var picture: [Int] = [], seen: [Seen] = []
        var repeats = 0
        var looks = 0
        /// The faces that can be seen without a closer look, and the smaller ones.
        var faces: [Face] = [], small: [Face] = []
        /// The last look went into every corner.
        var isThorough = false
        /// All faces and parts of the body, and whether they are nearly where they were at the look before.
        var known: [Seen] = []
        var isSlow = false
        /// Which way the people face, and what of them could not be made out.
        var memory = Memory()
        var missed: Set<BodyPart> = []
        /// The words seen last: they are read at every second look only.
        var texts: [Seen] = []
    }

    private func look(at image: CGImage, _ small: [Int], _ scene: inout Scene) throws -> [Seen] {
        let isFirst = scene.picture.isEmpty, isCalm = !isFirst && !zip(small, scene.picture).contains { abs($0 - $1) > 5 }
        if isCalm, scene.isThorough, scene.repeats < 5 {
            // Nothing has moved: the answer is the same.
            scene.repeats += 1
            return scene.seen
        }
        // Known small faces are looked for where they were, new ones in two parts of the picture after two others: half a second later all of it has been seen.
        scene.isThorough = isFirst || isCalm
        let next = scene.isThorough ? Part.thirds : [2 * scene.looks % 9, (2 * scene.looks + 1) % 9].map { Part.thirds[$0] }, reads = scene.looks % 2 == 0
        var faces: [Face] = [], new: [Face] = [], figures: [Figure] = [], words: [Seen] = []
        try Self.atOnce([{ faces = try self.faces(image) }, { new = try closer(image, next) }, { figures = try Figure.find(in: image) }, { if reads { words = try texts(image) } }])
        if reads { scene.texts = words }
        // Faces at the edge need a second look. It also comes when a face is gone, and now and then in any case.
        let needsEdges = scene.looks % 5 == 0 || faces.contains(where: \.box.isCut) || scene.faces.contains(where: { old in !faces.contains { $0.box.isAbout(old.box) } })
        let lost = scene.small.filter { old in !faces.contains { $0.box.isAbout(old.box) } }
        var mirrored: [Face] = [], old: [Face] = []
        try Self.atOnce([{ if needsEdges { mirrored = try self.faces(image, isMirrored: true) } }, { old = try again(image, lost) }])
        let close = old + new
        scene.faces = Face.single(faces, mirrored: mirrored)
        scene.small = Face.single(close.filter { new in !faces.contains { $0.box.isAbout(new.box) } })

        let people = try self.people(image, figures, &scene.memory, most: 2)
        let beside = people.faces(besides: scene.faces + scene.small), rest = people.parts + people.bodies(under: scene.faces + scene.small + beside, isWanted: wish.body) + scene.texts
        let known = Self.seen(scene.faces) + rest + (scene.small + beside).map { Seen(part: .face, score: 0, spot: $0.box) }
        scene.isSlow = scene.looks > 0 && known.count == scene.known.count && known.allSatisfy { new in
            // Small faces tremble more.
            let least = new.score == 0 ? 0.3 : 0.04
            return scene.known.contains { $0.part == new.part && abs($0.spot.x - new.spot.x) < new.spot.width * least && abs($0.spot.y - new.spot.y) < new.spot.height * least }
        }
        scene.known = known
        scene.looks += 1
        scene.missed = people.missed
        (scene.picture, scene.repeats) = (small, 0)
        scene.seen = Self.seen(Face.single(faces + close, mirrored: mirrored) + beside) + rest
        return scene.seen
    }

    /// A frame as it is, or turned upright.
    private static func upright(_ buffer: CVPixelBuffer, _ turn: CGImagePropertyOrientation) -> CGImage? {
        guard turn == .up else { return Picture.drawn(CIImage(cvPixelBuffer: buffer).oriented(turn)) }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        return image
    }

    /// The picture as 48 by 48 shades of gray.
    private static func small(_ image: CGImage) -> [Int] {
        let side = 48
        var bytes = [UInt8](repeating: 0, count: side * side)
        bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return bytes.map(Int.init)
    }

    /// Another scene.
    static func differs(_ new: [Int], from old: [Int]) -> Bool {
        let difference = zip(new, old).reduce(0) { $0 + abs($1.0 - $1.1) }, light = new.reduce(0, +)
        return Double(difference) / Double(new.count) > max(26, Double(light) / Double(new.count) * 0.34)
    }

    // MARK: Turned pictures

    /// How the picture is turned before the look, clockwise.
    enum Turn: CaseIterable {
        case none, right, over, left

        var orientation: CGImagePropertyOrientation {
            switch self {
            case .none: return .up
            case .right: return .right
            case .over: return .down
            case .left: return .left
            }
        }

        /// From a place in the turned picture to the same place in the picture as it was.
        func back(_ spot: Spot) -> Spot {
            switch self {
            case .none: return spot
            // The sides have changed places, so a bar keeps its own turn.
            case .right: return Spot(x: spot.y, y: 1 - spot.x, width: spot.height, height: spot.width, turn: spot.turn)
            case .left: return Spot(x: 1 - spot.y, y: spot.x, width: spot.height, height: spot.width, turn: spot.turn)
            case .over: return Spot(x: 1 - spot.x, y: 1 - spot.y, width: spot.width, height: spot.height, turn: spot.turn)
            }
        }
    }

    // MARK: Faces and eyes

    struct Face: Equatable {
        var score: Double
        /// From the brows to the chin, as Vision has it. A part of it can be beyond the edge of the picture.
        var box: Spot
        /// Where the forehead is.
        var up: CGVector
        /// A bar over the eyes.
        var eyes: Spot

        /// The whole face.
        var whole: Spot {
            let lies = abs(up.dx) > abs(up.dy)
            return Spot(x: box.x + up.dx * box.width * 0.12, y: box.y + up.dy * box.height * 0.12, width: box.width * (lies ? 1.3 : 1.12), height: box.height * (lies ? 1.12 : 1.3))
        }

        /// The same face seen twice counts once: the surer look stays. At the edge of the picture nobody sees the whole of it, so there it is as large as all looks together say.
        static func single(_ faces: [Face], mirrored: [Face] = []) -> [Face] {
            var kept: [Face] = []
            // A face whose middle is beyond the edge is only the mirror image of another one.
            let real = mirrored.filter { abs($0.box.x - 0.5) < 0.5 + $0.box.width * 0.1 && abs($0.box.y - 0.5) < 0.5 + $0.box.height * 0.1 }
            for new in faces.sorted(by: { $0.score > $1.score }) + real {
                if let old = kept.firstIndex(where: { $0.box.isAbout(new.box) }) {
                    if kept[old].box.isCut { kept[old].box = kept[old].box.together(new.box) }
                } else {
                    kept.append(new)
                }
            }
            return kept
        }
    }

    private static func seen(_ faces: [Face]) -> [Seen] {
        faces.flatMap { [Seen(part: .face, score: $0.score, spot: $0.whole), Seen(part: .eyes, score: $0.score, spot: $0.eyes)] }
    }

    /// Faces of any size, turned in any way. "isMirrored": the picture lies among its own mirror images, and a face that its edge cuts through is whole again.
    private func faces(_ image: CGImage, isMirrored: Bool = false) throws -> [Face] {
        let margin = isMirrored ? 0.25 : 0
        guard let picture = isMirrored ? Self.mirrored(image, margin) : image else { return [] }
        let places = VNDetectFaceRectanglesRequest(), marks = VNDetectFaceLandmarksRequest(), handler = VNImageRequestHandler(cgImage: picture, options: [:])
        try handler.perform([places])
        guard let found = places.results, !found.isEmpty else { return [] }
        // Asked without these places, it passes over every face that is not whole.
        marks.inputFaceObservations = found
        try handler.perform([marks])
        let size = CGSize(width: picture.width, height: picture.height)
        return found.map { face in
            let middle = CGPoint(x: face.boundingBox.midX, y: face.boundingBox.midY)
            func far(_ other: VNFaceObservation) -> CGFloat { hypot(other.boundingBox.midX - middle.x, other.boundingBox.midY - middle.y) }
            var own = Self.face(face, marks.results?.min { far($0) < far($1) }?.landmarks, size)
            func back(_ spot: Spot) -> Spot {
                let share = 1 + 2 * margin
                return Spot(x: spot.x * share - margin, y: spot.y * share - margin, width: spot.width * share, height: spot.height * share, turn: spot.turn)
            }
            (own.box, own.eyes) = (back(own.box), back(own.eyes))
            return own
        }
    }

    /// The picture, not larger than needed, and a part of its mirror images on every side.
    private static func mirrored(_ image: CGImage, _ margin: Double) -> CGImage? {
        let share = min(1, 960 / CGFloat(max(image.width, image.height))), width = (CGFloat(image.width) * share).rounded(), height = (CGFloat(image.height) * share).rounded()
        let across = (width * margin).rounded(), down = (height * margin).rounded()
        guard let context = CGContext(data: nil, width: Int(width + 2 * across), height: Int(height + 2 * down), bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = share < 1 ? .low : .none
        for column in 0..<3 {
            for row in 0..<3 {
                context.saveGState()
                context.translateBy(x: across + (column == 2 ? 2 * width : 0), y: down + (row == 2 ? 2 * height : 0))
                context.scaleBy(x: column == 1 ? 1 : -1, y: row == 1 ? 1 : -1)
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                context.restoreGState()
            }
        }
        return context.makeImage()
    }

    private static func face(_ face: VNFaceObservation, _ marks: VNFaceLandmarks2D?, _ size: CGSize) -> Face {
        // Vision counts from the lower left corner.
        let box = face.boundingBox, place = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
        func middle(_ part: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let points = part?.pointsInImage(imageSize: size), !points.isEmpty else { return nil }
            let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            return CGPoint(x: sum.x / CGFloat(points.count), y: size.height - sum.y / CGFloat(points.count))
        }
        let side = (place.width * place.height).squareRoot()
        // Without marks the eyes are where they usually are.
        let roll = -(face.roll?.doubleValue ?? 0), usual = CGVector(dx: sin(roll), dy: -cos(roll))
        var left = CGPoint(x: place.midX + usual.dx * side * 0.2 + usual.dy * side * 0.2, y: place.midY + usual.dy * side * 0.2 - usual.dx * side * 0.2)
        var right = CGPoint(x: place.midX + usual.dx * side * 0.2 - usual.dy * side * 0.2, y: place.midY + usual.dy * side * 0.2 + usual.dx * side * 0.2)
        if let one = middle(marks?.leftEye), let other = middle(marks?.rightEye) { (left, right) = (one, other) }
        let eyes = CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2)
        var up = usual
        if let mouth = middle(marks?.outerLips) {
            let far = hypot(eyes.x - mouth.x, eyes.y - mouth.y)
            if far > 1 { up = CGVector(dx: (eyes.x - mouth.x) / far, dy: (eyes.y - mouth.y) / far) }
        }
        let width = max(hypot(right.x - left.x, right.y - left.y) + side * 0.42, side * 0.5)
        var turn = atan2(right.y - left.y, right.x - left.x) * 180 / .pi
        if turn > 90 { turn -= 180 } else if turn < -90 { turn += 180 }
        func spot(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ turn: Double = 0) -> Spot {
            Spot(x: x / size.width, y: y / size.height, width: width / size.width, height: height / size.height, turn: turn)
        }
        return Face(score: Double(face.confidence), box: spot(place.midX, place.midY, place.width, place.height), up: up, eyes: spot(eyes.x, eyes.y, width, max(side * 0.2, width * 0.27), turn))
    }

    // MARK: Bodies

    /// What is known about people from one look into a video to the next.
    struct Memory {
        fileprivate var fronts: [(middle: CGPoint, front: Figure.Front, look: Int)] = []
        /// Where a closer look was of no use: the next one there comes a little later.
        private var vain: [(place: CGRect, look: Int)] = []
        fileprivate var look = 0

        fileprivate mutating func begin() {
            look += 1
            fronts.removeAll { look - $0.look > 4 }
            vain.removeAll { look - $0.look > 4 }
        }

        fileprivate mutating func giveUp(_ place: CGRect) { if !isVain(place) { vain.append((place, look)) } }
        fileprivate func isVain(_ place: CGRect) -> Bool { vain.contains { hypot($0.place.midX - place.midX, $0.place.midY - place.midY) < 0.3 * max(place.width, place.height) } }
    }

    /// Everybody in one picture.
    private struct People {
        var maps: [BodyMap] = []
        var parts: [Seen] = []
        var missed: Set<BodyPart> = []
        let size: CGSize

        /// Where there is a face there is a body, even when macOS sees no joint of it: somebody close to the camera, or half hidden. It goes down from
        /// the chin, and the outline of the people does the rest.
        func bodies(under faces: [Face], isWanted: Bool) -> [Seen] {
            guard isWanted else { return [] }
            let torsos = parts.filter { $0.part == .torso }.map(\.spot)
            /// The torso may lie: its sides are turned with it.
            func isIn(_ torso: Spot, _ point: CGPoint) -> Bool {
                let x = Double(point.x) - torso.x * Double(size.width), y = Double(point.y) - torso.y * Double(size.height)
                let sine = sin(torso.turn * Double.pi / 180), cosine = cos(torso.turn * Double.pi / 180)
                let across = x * cosine + y * sine, down = y * cosine - x * sine
                return abs(across) < torso.width * Double(size.width) / 2 && abs(down) < torso.height * Double(size.height) / 2
            }
            return faces.compactMap { face in
                let width = CGFloat(face.box.width) * size.width, turn = Self.lean(Double(atan2(face.up.dx, -face.up.dy)) * 180 / Double.pi), down = CGVector(dx: -sin(turn * Double.pi / 180), dy: cos(turn * Double.pi / 180))
                let neck = CGPoint(x: CGFloat(face.box.x) * size.width - face.up.dx * width * 0.7, y: CGFloat(face.box.y) * size.height - face.up.dy * width * 0.7)
                func below(_ far: CGFloat) -> CGPoint { CGPoint(x: neck.x + down.dx * width * far, y: neck.y + down.dy * width * far) }
                // The chest under this face lies in the torso of somebody known already.
                guard width > 0, !torsos.contains(where: { isIn($0, below(1.1)) }) else { return nil }
                let middle = below(2.8)
                let spot = Spot(x: Double(middle.x / size.width), y: Double(middle.y / size.height), width: Double(4.4 * width / size.width), height: Double(5 * width / size.height), turn: turn)
                return spot.seen.area > 0 ? Seen(part: .torso, score: 0.5, spot: spot) : nil
            }
        }

        /// How far a body leans under a head that leans this far, in degrees: hardly at all. Only somebody who lies does so with both.
        static func lean(_ head: Double) -> Double {
            let far = abs(head)
            return far >= 90 ? head : (far < 45 ? far * 0.4 : 18 + (far - 45) * 1.6) * (head < 0 ? -1 : 1)
        }

        /// The faces that only the joints have given away.
        func faces(besides known: [Face]) -> [Face] {
            maps.compactMap { $0.face(in: size) }.filter { new in !known.contains { $0.box.isAbout(new.box) || $0.whole.contains((new.box.x, new.box.y)) } }
        }
    }

    /// "found": the figures that can be seen without a closer look. "most": how many people who are hard to make out get one at once.
    private func people(_ image: CGImage, _ found: [Figure], _ memory: inout Memory, most: Int) throws -> People {
        try Task.checkCancellation()
        let size = CGSize(width: image.width, height: image.height)
        var figures = Figure.single(found)
        guard wish.body else { return People(maps: figures.compactMap { BodyMap($0) }, size: size) }
        memory.begin()
        let people = try Self.persons(image)
        func isKnown(_ person: CGRect) -> Bool { figures.contains { $0.isWhole && Self.belongs($0, to: person, in: size) } }
        if people.contains(where: { !isKnown($0) && !memory.isVain($0) }) || (figures.isEmpty && memory.look % 3 == 1) {
            figures = Figure.single(try figures + Turn.allCases.dropFirst().flatMap { try Figure.find(in: image, $0) })
        }
        // Somebody small or half hidden: the look goes to this place only. In a video they take turns.
        let hard = people.filter { !isKnown($0) && !memory.isVain($0) }, first = hard.isEmpty ? 0 : memory.look % hard.count, tried = (hard[first...] + hard[..<first]).prefix(most)
        for person in tried {
            let place = person.larger(0.08, in: size)
            guard let part = image.cropping(to: place) else { continue }
            figures = Figure.single(try figures + Turn.allCases.flatMap { try Figure.find(in: part, $0) }.map { $0.moved(place.minX, place.minY) })
        }
        // Which way somebody faces does not change from one moment to the next.
        var deepLooks = 0
        for index in figures.indices where BodyMap(figures[index])?.needsDepth ?? true {
            let box = figures[index].box
            if figures[index].isWhole, let known = memory.fronts.last(where: { hypot($0.middle.x - box.midX, $0.middle.y - box.midY) < 0.4 * max(box.width, box.height) }) {
                figures[index].front = known.front
                continue
            }
            guard deepLooks < most, figures[index].isWhole || !memory.isVain(box) else { continue }
            deepLooks += 1
            let whole = people.filter { $0.intersects(box) }.max { $0.intersection(box).area < $1.intersection(box).area }?.union(box) ?? box
            guard let deep = try Self.deep(image, whole.larger(0.12, in: size)), figures[index].agrees(with: deep) else { continue }
            figures[index].complete(with: deep)
            if let front = deep.front { memory.fronts.append((CGPoint(x: box.midX, y: box.midY), front, memory.look)) }
        }
        // People without a single joint: bent double, or without a head.
        for person in people where deepLooks < most && !memory.isVain(person) && !figures.contains(where: { ($0.hasShoulders || $0.hasHips) && Self.belongs($0, to: person, in: size) }) {
            deepLooks += 1
            if let deep = try Self.deep(image, person.larger(0.12, in: size)) { figures.append(deep) }
        }
        for person in tried where !isKnown(person) { memory.giveUp(person) }
        for figure in figures where !figure.isWhole { memory.giveUp(figure.box) }
        // Whoever stands as a whole in the picture is a good deal larger than the torso alone.
        func largest(_ figure: Figure) -> CGFloat {
            guard let place = people.filter({ $0.contains(figure.box.middle) || $0.intersection(figure.box).area > 0.5 * $0.area }).max(by: { $0.area < $1.area }) else { return .infinity }
            let isCut = place.minX < 0.01 * size.width || place.minY < 0.01 * size.height || place.maxX > 0.99 * size.width || place.maxY > 0.99 * size.height
            return (isCut ? 1.3 : 0.8) * max(place.width, place.height)
        }
        let known = figures.compactMap { figure in BodyMap(figure, most: largest(figure)).map { (figure: figure, map: $0) } }, maps = known.map(\.map)
        // Whoever cannot be made out is covered as a whole when the torso has to be: better too much than too little.
        let nobody = people.filter { person in person.height > 0.12 * size.height && !known.contains { Self.belongs($0.figure, to: person, in: size) } }
        let isLost = !nobody.isEmpty || (people.isEmpty && maps.isEmpty && Ground.holdsPeople(image))
        let whole = (nobody.isEmpty && isLost ? [CGRect(origin: .zero, size: size)] : nobody).map { Seen(part: .torso, score: 0.5, spot: Spot(left: $0.minX / size.width, top: $0.minY / size.height, width: $0.width / size.width, height: $0.height / size.height)) }
        return People(maps: maps, parts: Self.single(maps.flatMap { $0.parts(BodyPart.body, in: size) } + whole), missed: isLost ? BodyPart.places : maps.reduce(into: []) { $0.formUnion($1.missed(in: size)) }, size: size)
    }

    /// Somebody small in front of somebody large says nothing about the large one.
    private static func belongs(_ figure: Figure, to person: CGRect, in size: CGSize) -> Bool {
        person.larger(0.1, in: size).contains(figure.box.middle) && max(figure.box.width, figure.box.height) > 0.28 * max(person.width, person.height)
    }

    /// Where people are, whatever they do.
    private static func persons(_ image: CGImage) throws -> [CGRect] {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let width = CGFloat(image.width), height = CGFloat(image.height)
        return (request.results ?? []).filter { $0.confidence > 0.5 }.map { CGRect(x: $0.boundingBox.minX * width, y: (1 - $0.boundingBox.maxY) * height, width: $0.boundingBox.width * width, height: $0.boundingBox.height * height) }
            .sorted { $0.area > $1.area }
    }

    private static func deep(_ image: CGImage, _ place: CGRect) throws -> Figure? {
        guard let part = image.cropping(to: place) else { return nil }
        return try Figure.deep(in: part)?.moved(place.minX, place.minY)
    }

    /// The same part seen twice counts once: the surer look stays.
    static func single(_ all: [Seen]) -> [Seen] {
        var kept: [Seen] = []
        for new in all.sorted(by: { $0.score > $1.score }) {
            // Somebody small in front of somebody large is another person, although one torso lies in the other.
            guard !kept.contains(where: { $0.part == new.part && (new.part == .torso ? $0.spot.shares(with: new.spot) > 0.45 : $0.spot.isAbout(new.spot)) }) else { continue }
            kept.append(new)
        }
        return kept
    }

    // MARK: Words

    /// Every line of a text with its place, whatever its language is.
    private func texts(_ image: CGImage) throws -> [Seen] {
        guard wish.text else { return [] }
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest(), width = CGFloat(image.width), height = CGFloat(image.height)
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = true
        request.minimumTextHeight = Float(8 / height)
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).prefix(600).map { line in
            func point(_ corner: CGPoint) -> CGPoint { CGPoint(x: corner.x * width, y: (1 - corner.y) * height) }
            let (left, right, below) = (point(line.topLeft), point(line.topRight), point(line.bottomLeft)), across = hypot(right.x - left.x, right.y - left.y), down = hypot(below.x - left.x, below.y - left.y)
            let middle = CGPoint(x: line.boundingBox.midX * width, y: (1 - line.boundingBox.midY) * height)
            // A little more on every side: letters have tails.
            return Seen(part: .text, score: 0.7, spot: Spot(x: middle.x / width, y: middle.y / height, width: (across + down * 0.3) / width, height: down * 1.15 / height, turn: Double(atan2(right.y - left.y, right.x - left.x)) * 180 / .pi))
        }
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
    var middle: CGPoint { CGPoint(x: midX, y: midY) }

    /// With some room around it, in whole pixels of the picture.
    func larger(_ share: CGFloat, in picture: CGSize) -> CGRect {
        insetBy(dx: -share * width, dy: -share * height).integral.intersection(CGRect(origin: .zero, size: picture))
    }
}
