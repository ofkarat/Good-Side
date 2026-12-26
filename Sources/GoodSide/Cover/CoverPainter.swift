// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import CoreImage

/// Puts the covers on a picture. The preview and the saved file both come through here: what was seen is what is saved.
enum CoverPainter {
    /// "people" tells them from the background; it is asked only when somebody is covered along the outline of the body.
    static func paint(_ veil: Veil, at time: Double, on picture: CIImage, people: () -> CIImage) -> CIImage {
        let covers = veil.covers(at: time)
        guard !covers.isEmpty else { return picture }
        let outline = covers.contains { $0.shape == .figure } ? people() : nil
        return covers.reduce(picture) { cover($0, $1, veil.style, outline) }
    }

    private static func cover(_ picture: CIImage, _ cover: Veil.Cover, _ style: CoverStyle, _ people: CIImage?) -> CIImage {
        let frame = picture.extent
        guard !frame.isEmpty, !frame.isInfinite else { return picture }
        let spot = cover.spot, size = CGSize(width: spot.width * frame.width, height: spot.height * frame.height)
        guard size.width > 0, size.height > 0 else { return picture }
        var style = style
        // A sticker needs something to stand on. Over words and over everything the picture itself is taken apart.
        if style.kind == .sticker, cover.isText || cover.shape == .whole { style.kind = .pixels }
        let measure = CoverMeasure(style: style, picture: frame.size, place: size)
        if cover.shape == .whole { return hidden(picture, frame, measure).cropped(to: frame) }

        // Core Image counts from the lower left corner.
        let place = CGAffineTransform(translationX: frame.minX + spot.x * frame.width, y: frame.minY + (1 - spot.y) * frame.height).rotated(by: -spot.turn * .pi / 180)
        if style.kind == .sticker { return sticker(style.sticker, cover, size, place, picture) }
        let edge = CGFloat(measure.edge), box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let area = box.insetBy(dx: -edge, dy: -edge).applying(place).insetBy(dx: -2, dy: -2).integral.intersection(frame)
        guard !area.isEmpty else { return picture }
        if cover.shape == .figure {
            // Along the outline of the body, and in any case where it surely is.
            let core = mask(.oval, box.insetBy(dx: size.width * 0.29, dy: size.height * 0.12), edge * 0.4).transformed(by: place).composited(over: CIImage(color: .black)).cropped(to: area)
            let whole = people.map { outline($0, frame).applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: mask(.box, box, edge).transformed(by: place).composited(over: CIImage(color: .black)).cropped(to: area)]).cropped(to: area) }
            let both = whole.map { $0.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: core]) } ?? core
            return hidden(picture, area, measure).cropped(to: area).applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: picture, kCIInputMaskImageKey: both.cropped(to: area)]).cropped(to: frame).composited(over: picture)
        }
        return hidden(picture, area, measure).cropped(to: area)
            .applyingFilter("CIBlendWithAlphaMask", parameters: [kCIInputBackgroundImageKey: picture, kCIInputMaskImageKey: mask(cover.shape, box, edge).transformed(by: place).cropped(to: area)])
            .cropped(to: frame)
    }

    /// The people, a little larger than they are, so that no edge of them looks out. White on black.
    private static func outline(_ people: CIImage, _ frame: CGRect) -> CIImage {
        let steep: CGFloat = 3.4, middle: CGFloat = 0.3
        return people.clampedToExtent().applyingGaussianBlur(sigma: (frame.width * frame.height).squareRoot() * 0.004).cropped(to: frame)
            .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: steep, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: steep, y: 0, z: 0, w: 0), "inputBVector": CIVector(x: steep, y: 0, z: 0, w: 0),
                                                          "inputBiasVector": CIVector(x: 0.5 - middle * steep, y: 0.5 - middle * steep, z: 0.5 - middle * steep, w: 0)]).applyingFilter("CIColorClamp")
    }

    /// What is seen instead of the picture.
    private static func hidden(_ picture: CIImage, _ area: CGRect, _ measure: CoverMeasure) -> CIImage {
        switch measure.style.kind {
        case .solid:
            let parts = Tone(measure.style.color).parts
            return CIImage(color: CIColor(red: parts[0], green: parts[1], blue: parts[2]))
        case .pixels, .sticker:
            // Softened first: every square has the color of everything under it, not of a single point.
            return picture.clampedToExtent().applyingGaussianBlur(sigma: measure.block / 2.5)
                .applyingFilter("CIPixellate", parameters: [kCIInputCenterKey: CIVector(x: area.midX, y: area.midY), kCIInputScaleKey: measure.block])
        case .fog:
            // Made small, softened and made large again. What is lost on the way cannot be brought back.
            let less = max(1, measure.radius / 3.2)
            return picture.clampedToExtent()
                .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: 1 / less, kCIInputAspectRatioKey: 1])
                .applyingGaussianBlur(sigma: measure.radius / less)
                .transformed(by: CGAffineTransform(scaleX: less, y: less))
        }
    }

    /// White where the picture is covered, clear where it is not, and something in between at the edge.
    private static func mask(_ shape: CoverShape, _ box: CGRect, _ edge: CGFloat) -> CIImage {
        let least = min(box.width, box.height)
        if shape == .oval {
            let share = max(edge, 1.5) / least, side: CGFloat = 100
            let circle = CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(x: 0, y: 0), "inputRadius0": side * max(0, 1 - share), "inputRadius1": side * (1 + share),
                                                                         "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1), "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0)])
            return (circle?.outputImage ?? CIImage()).transformed(by: CGAffineTransform(scaleX: box.width / 2 / side, y: box.height / 2 / side))
        }
        let corner = least * (shape == .bar ? 0.22 : 0.06)
        let plate = CIFilter(name: "CIRoundedRectangleGenerator", parameters: ["inputExtent": CIVector(cgRect: box), "inputRadius": corner, "inputColor": CIColor(red: 1, green: 1, blue: 1, alpha: 1)])
        let sharp = plate?.outputImage ?? CIImage()
        return edge > 1 ? sharp.applyingGaussianBlur(sigma: edge / 4) : sharp
    }

    // MARK: Stickers

    private static let lock = NSLock()
    private static var drawn: [String: CIImage] = [:]

    /// So large that everything under it is gone.
    private static func sticker(_ sign: String, _ cover: Veil.Cover, _ size: CGSize, _ place: CGAffineTransform, _ picture: CIImage) -> CIImage {
        guard let sign = drawing(sign) else { return picture }
        let own = sign.extent, side = cover.shape == .bar ? size.width * 1.06 : max(size.width, size.height) * (cover.shape == .box || cover.shape == .figure ? 1.05 : 1.12), share = side / max(own.width, own.height)
        let layer = sign.transformed(by: CGAffineTransform(translationX: -own.midX, y: -own.midY).concatenating(CGAffineTransform(scaleX: share, y: share)).concatenating(place))
        return layer.composited(over: picture).cropped(to: picture.extent)
    }

    /// One sign as a picture. It is drawn once, however many frames there are.
    static func drawing(_ sign: String) -> CIImage? {
        let sign = sign.first.map(String.init) ?? "❤️"
        if let known = lock.withLock({ drawn[sign] }) { return known }
        let side: CGFloat = 480, line = CTLineCreateWithAttributedString(NSAttributedString(string: sign, attributes: [.font: NSFont.systemFont(ofSize: 380, weight: .bold), .foregroundColor: NSColor.white]))
        guard let context = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let bounds = CTLineGetImageBounds(line, context)
        guard !bounds.isNull, bounds.width > 1, bounds.height > 1 else { return nil }
        context.textPosition = CGPoint(x: side / 2 - bounds.midX, y: side / 2 - bounds.midY)
        CTLineDraw(line, context)
        // Only the sign itself: the empty place around it would make it smaller than what it covers.
        let edge = bounds.offsetBy(dx: side / 2 - bounds.midX, dy: side / 2 - bounds.midY).insetBy(dx: -1, dy: -1).integral.intersection(CGRect(x: 0, y: 0, width: side, height: side))
        guard let image = context.makeImage() else { return nil }
        let picture = CIImage(cgImage: image).cropped(to: edge)
        lock.withLock { drawn[sign] = picture }
        return picture
    }
}
