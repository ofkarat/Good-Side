// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import CoreImage
import CoreText

/// Draws the watermark: into a layer over a photo or a video, onto a page of a PDF, or into a picture for Word.
struct MarkPainter: @unchecked Sendable {
    let mark: Mark
    /// Instead of a text.
    let logo: CGImage?
    /// Dark letters, for light pictures.
    let isDark: Bool

    var isEmpty: Bool { mark.usesPicture ? logo == nil : mark.words.isEmpty }

    // MARK: One mark

    private var ink: CGColor {
        switch mark.ink {
        case .auto: return CGColor(gray: isDark ? 0.08 : 1, alpha: 1)
        case .white: return CGColor(gray: 1, alpha: 1)
        case .black: return CGColor(gray: 0.08, alpha: 1)
        case .own: return Tone(mark.color).native.cgColor
        }
    }

    /// Around the letters: the other end of the gray scale.
    private var rim: CGColor {
        let isLight = ink.converted(to: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, intent: .defaultIntent, options: nil)?.components?.first.map { $0 > 0.5 } ?? true
        return CGColor(gray: isLight ? 0 : 1, alpha: 0.85)
    }

    private func font(_ size: CGFloat) -> NSFont {
        let system = NSFont.systemFont(ofSize: size, weight: .bold)
        func kind(_ design: NSFontDescriptor.SystemDesign) -> NSFont { system.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? system }
        switch mark.font {
        case .rounded: return kind(.rounded)
        case .serif: return kind(.serif)
        case .mono: return kind(.monospaced)
        default: return mark.font.fileName.flatMap { NSFont(name: $0, size: size) } ?? system
        }
    }

    /// The text in one line. Its color is that of the context.
    private func line(_ letter: CGFloat) -> CTLine {
        let text = mark.words.components(separatedBy: .newlines).joined(separator: " ")
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font(letter), .kern: letter * 0.03, NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true]))
    }

    /// One mark with its size and the way to draw it around the point zero.
    private func piece(_ letter: CGFloat) -> (size: CGSize, draw: (CGContext) -> Void) {
        if mark.usesPicture {
            guard let logo else { return (.zero, { _ in }) }
            var size = CGSize(width: letter * 2.4 * CGFloat(logo.width) / CGFloat(max(logo.height, 1)), height: letter * 2.4)
            if size.width > letter * 14 { size = CGSize(width: letter * 14, height: letter * 14 * CGFloat(logo.height) / CGFloat(max(logo.width, 1))) }
            return (size, { $0.draw(logo, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)) })
        }
        let line = line(letter), bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !bounds.isNull, bounds.width > 0 else { return (.zero, { _ in }) }
        let contour = letter * 0.11 * mark.contour / 100
        return (bounds.size, { context in
            context.textMatrix = .identity
            // The line first: half of it lies under the letters.
            for mode in contour > 0 ? [CGTextDrawingMode.stroke, .fill] : [.fill] {
                context.setTextDrawingMode(mode)
                context.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
                CTLineDraw(line, context)
            }
        })
    }

    func plan(_ size: CGSize) -> MarkPlan { MarkPlan(size: size, piece: piece(MarkPlan.letter(size, mark)).size, mark: mark) }

    // MARK: All of them

    /// Over a picture or a page of this size, counted from its lower left corner.
    func draw(in context: CGContext, size: CGSize) {
        let plan = plan(size)
        draw(in: context, plan, at: mark.isPattern ? plan.pattern() : [plan.single])
    }

    fileprivate func draw(in context: CGContext, _ plan: MarkPlan, at places: [CGPoint]) {
        guard !isEmpty, !places.isEmpty else { return }
        let piece = piece(MarkPlan.letter(plan.size, mark))
        context.saveGState()
        context.setAlpha(mark.opacity / 100)
        // As one whole: where letters touch, they are not darker.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(ink)
        if mark.contour > 0 {
            context.setStrokeColor(rim)
            context.setLineWidth(MarkPlan.letter(plan.size, mark) * 0.11 * mark.contour / 100)
            context.setLineJoin(.round)
        }
        context.interpolationQuality = .high
        for place in places {
            context.saveGState()
            context.translateBy(x: place.x, y: place.y)
            context.rotate(by: mark.angle * .pi / 180)
            piece.draw(context)
            context.restoreGState()
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// A clear picture with the watermark for a page of this size, given in points.
    func png(_ size: CGSize, scale: CGFloat = 2) -> Data {
        let large = CGSize(width: size.width * scale, height: size.height * scale)
        guard let image = Self.picture(large, { draw(in: $0, size: large) }) else { return Data() }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) ?? Data()
    }

    fileprivate static func picture(_ size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: max(1, Int(size.width.rounded(.up))), height: max(1, Int(size.height.rounded(.up))), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        draw(context)
        return context.makeImage()
    }
}

/// The watermark drawn once, to be laid over a photo or over every frame of a video.
struct MarkLayer: @unchecked Sendable {
    private let picture: CIImage
    private let plan: MarkPlan
    /// How far the pattern reaches beyond the picture, so that it can move.
    private let margin: CGFloat

    /// Nil: there is nothing to draw.
    init?(_ painter: MarkPainter, size: CGSize, isVideo: Bool) {
        guard !painter.isEmpty, size.width > 0, size.height > 0 else { return nil }
        let plan = painter.plan(size), moves = isVideo && painter.mark.motion != .still
        self.plan = plan
        guard plan.piece.width > 0 else { return nil }
        let drawn: CGImage?
        if painter.mark.isPattern {
            let margin = moves ? hypot(plan.period.width, plan.period.height).rounded(.up) : 0
            self.margin = margin
            drawn = MarkPainter.picture(CGSize(width: size.width + 2 * margin, height: size.height + 2 * margin)) { context in
                context.translateBy(x: margin, y: margin)
                painter.draw(in: context, plan, at: plan.pattern(margin: margin))
            }
        } else {
            // Only the mark itself, with its turn and a little room.
            let side = hypot(plan.piece.width, plan.piece.height) * 1.1 + 4
            margin = side / 2
            drawn = MarkPainter.picture(CGSize(width: side, height: side)) { painter.draw(in: $0, plan, at: [CGPoint(x: side / 2, y: side / 2)]) }
        }
        guard let drawn else { return nil }
        picture = CIImage(cgImage: drawn)
    }

    func lay(over frame: CIImage, at time: Double) -> CIImage {
        let corner = frame.extent.origin
        var place = CGPoint(x: corner.x - margin, y: corner.y - margin), strength: CGFloat = 1
        if margin > 0 {
            if plan.mark.isPattern {
                let shift: CGPoint
                (shift, strength) = plan.shift(at: time)
                place.x += shift.x
                place.y += shift.y
            } else {
                let spot: CGPoint
                (spot, strength) = plan.spot(at: time)
                place.x += spot.x
                place.y += spot.y
            }
        }
        guard strength > 0 else { return frame }
        // Whole pixels: the letters stay sharp.
        var layer = picture.transformed(by: CGAffineTransform(translationX: place.x.rounded(), y: place.y.rounded()))
        if strength < 1 {
            layer = layer.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: strength)])
        }
        return layer.composited(over: frame).cropped(to: frame.extent)
    }
}
