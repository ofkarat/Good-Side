// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage

/// Which part of a picture goes into the copy and which way round. The same arithmetic for the preview, for the covers on it and for the file.
struct Framing: Codable, Equatable, Sendable {
    /// The shapes most places want their pictures in.
    enum Shape: String, Codable, CaseIterable, Sendable {
        case own, square, portrait, photo, story, wide

        /// Width by height. Nil: the shape the picture has.
        var ratio: (across: Double, down: Double)? {
            switch self {
            case .own: return nil
            case .square: return (1, 1)
            case .portrait: return (4, 5)
            case .photo: return (3, 4)
            case .story: return (9, 16)
            case .wide: return (16, 9)
            }
        }
    }

    /// Nothing is cut away: what stays empty beside the picture is filled.
    enum Margin: String, Codable, CaseIterable, Sendable { case none, fog, white, black }

    var shape = Shape.own
    var margin = Margin.none
    var isMirrored = false
    /// Quarter turns, clockwise.
    var turns = 0
    /// In percent: how much closer the picture comes.
    var zoom = 100.0
    /// The middle of what stays, in shares of the turned picture.
    var x = 0.5, y = 0.5
    /// How many pixels the shorter side of the copy has at most. 0: as many as it had.
    var side = 0
    static let sides = [0, 2160, 1080, 720]

    var isUsual: Bool { shape == .own && !isMirrored && turns % 4 == 0 && zoom <= 100.5 && side == 0 }

    // MARK: Arithmetic

    private func turned(_ size: CGSize) -> CGSize { turns % 2 == 0 ? size : CGSize(width: size.height, height: size.width) }

    /// What stays of the turned picture, in its shares, counted from the upper left corner. With margins it reaches beyond the picture.
    func part(of size: CGSize) -> CGRect {
        let whole = turned(size)
        guard whole.width > 0, whole.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let ratio = shape.ratio.map { CGFloat($0.across / $0.down) } ?? whole.width / whole.height, closer = CGFloat(max(1, zoom / 100))
        // The largest place of this shape inside of the picture, or the smallest one that holds all of it.
        let across = (margin == .none ? min(whole.width, whole.height * ratio) : max(whole.width, whole.height * ratio)) / closer, down = across / ratio
        func start(_ middle: CGFloat, _ share: CGFloat) -> CGFloat { share >= 1 ? (1 - share) / 2 : min(max(middle - share / 2, 0), 1 - share) }
        let width = across / whole.width, height = down / whole.height
        return CGRect(x: start(CGFloat(x), width), y: start(CGFloat(y), height), width: width, height: height)
    }

    /// The size of the copy in whole pixels. A video needs even ones. Nothing makes it larger: its shorter side is not longer than that of the picture.
    func size(of size: CGSize) -> CGSize {
        guard !isUsual else { return size }
        let whole = turned(size), part = part(of: size), width = part.width * whole.width, height = part.height * whole.height
        let most = side > 0 ? min(CGFloat(side), whole.width, whole.height) : min(whole.width, whole.height), share = min(1, most / max(min(width, height), 1))
        func even(_ value: CGFloat) -> CGFloat { max(2, (value / 2).rounded() * 2) }
        return CGSize(width: even(width * share), height: even(height * share))
    }

    /// "picture": upright, from the point zero. So is what comes out of it.
    func apply(to picture: CIImage) -> CIImage {
        let own = picture.extent.size
        guard !isUsual, own.width > 0, own.height > 0, !picture.extent.isInfinite else { return picture }
        let ways: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        let standing = picture.oriented(ways[((turns % 4) + 4) % 4]), whole = standing.extent, part = part(of: own), target = size(of: own)
        // Core Image counts from below.
        let place = CGRect(x: whole.minX + part.minX * whole.width, y: whole.minY + (1 - part.maxY) * whole.height, width: part.width * whole.width, height: part.height * whole.height)
        let frame = CGRect(origin: .zero, size: target)
        var new = Self.moved(standing, place, target)
        if part.width > 1.0005 || part.height > 1.0005 { new = new.composited(over: filling(standing, frame)) }
        if isMirrored { new = new.transformed(by: CGAffineTransform(scaleX: -1, y: 1).concatenating(CGAffineTransform(translationX: target.width, y: 0))) }
        return new.cropped(to: frame)
    }

    /// This place of the picture fills the copy.
    private static func moved(_ picture: CIImage, _ place: CGRect, _ target: CGSize) -> CIImage {
        let across = target.width / place.width, down = target.height / place.height
        guard down < 0.75 else { return picture.transformed(by: CGAffineTransform(translationX: -place.minX, y: -place.minY).concatenating(CGAffineTransform(scaleX: across, y: down))) }
        // Much smaller: every point is made of all those under it, and the edge of the picture stays sharp.
        let own = picture.extent, edge = CGRect(x: (own.minX - place.minX) * across, y: (own.minY - place.minY) * down, width: own.width * across, height: own.height * down)
        return picture.clampedToExtent().transformed(by: CGAffineTransform(translationX: -place.minX, y: -place.minY)).applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: down, kCIInputAspectRatioKey: across / down]).cropped(to: edge)
    }

    /// What is seen where the picture does not reach.
    private func filling(_ picture: CIImage, _ frame: CGRect) -> CIImage {
        switch margin {
        case .none, .black: return CIImage(color: .black).cropped(to: frame)
        case .white: return CIImage(color: .white).cropped(to: frame)
        case .fog:
            // The picture itself, as large as the copy and far out of focus. It is made small first: nobody sees the difference, and it is much quicker.
            let less = max(1, min(frame.width, frame.height) / 96), small = CGRect(x: 0, y: 0, width: (frame.width / less).rounded(.up), height: (frame.height / less).rounded(.up))
            return GroundPainter.filling(picture, small).clampedToExtent().applyingGaussianBlur(sigma: 5).cropped(to: small)
                .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0.82, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0.82, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: 0.82, w: 0)])
                .clampedToExtent().transformed(by: CGAffineTransform(scaleX: frame.width / small.width, y: frame.height / small.height)).cropped(to: frame)
        }
    }
}

/// From places in the file to places in its copy and back. Both are shares of their pictures.
struct FramingMap: Equatable {
    private let framing: Framing
    private let own: CGSize, out: CGSize
    private let part: CGRect

    init(_ framing: Framing, _ size: CGSize) {
        (self.framing, own) = (framing, size)
        (out, part) = (framing.size(of: size), framing.isUsual ? CGRect(x: 0, y: 0, width: 1, height: 1) : framing.part(of: size))
    }

    private var turns: Int { framing.isUsual ? 0 : ((framing.turns % 4) + 4) % 4 }
    private var isMirrored: Bool { !framing.isUsual && framing.isMirrored }

    /// A quarter turn takes the upper left corner to the upper right one.
    private func turned(_ x: Double, _ y: Double, _ count: Int) -> (x: Double, y: Double) { (0..<count).reduce((x: x, y: y)) { now, _ in (x: 1 - now.y, y: now.x) } }

    func seen(_ spot: Spot) -> Spot {
        let place = turned(spot.x, spot.y, turns)
        var x = (place.x - part.minX) / part.width, turn = spot.turn + Double(turns) * 90
        if isMirrored { (x, turn) = (1 - x, -turn) }
        // The sides keep their lengths in pixels: the part has come closer by what the copy is larger than it was.
        let closer = closer
        return Spot(x: x, y: (place.y - part.minY) / part.height, width: spot.width * own.width * closer / out.width, height: spot.height * own.height * closer / out.height, turn: Self.short(turn))
    }

    func kept(_ spot: Spot) -> Spot {
        let across = isMirrored ? 1 - spot.x : spot.x, turn = (isMirrored ? -spot.turn : spot.turn) - Double(turns) * 90, closer = closer
        let place = turned(part.minX + across * part.width, part.minY + spot.y * part.height, (4 - turns) % 4)
        return Spot(x: place.x, y: place.y, width: spot.width * out.width / closer / own.width, height: spot.height * out.height / closer / own.height, turn: Self.short(turn))
    }

    /// The copy may be rounded to whole pixels.
    private var closer: Double { out.width / max(part.width * (turns % 2 == 0 ? own.width : own.height), 1e-6) }

    /// A bar turned by half a turn is the same bar.
    private static func short(_ turn: Double) -> Double {
        let rest = turn.truncatingRemainder(dividingBy: 180)
        return rest > 90 ? rest - 180 : rest <= -90 ? rest + 180 : rest
    }
}
