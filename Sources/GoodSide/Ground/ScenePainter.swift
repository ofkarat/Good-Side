// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreGraphics
import CoreImage

/// Draws the scenes. What stands still is drawn once, what moves is a few small pictures that wander over it.
enum ScenePainter {
    /// As large as the picture it lies behind, from the point zero.
    static func paint(_ scene: Scene, _ size: CGSize, at time: Double) -> CIImage {
        let frame = CGRect(origin: .zero, size: size), side = min(size.width, size.height)
        guard side >= 1 else { return CIImage(color: .black).cropped(to: frame) }
        let still = CIImage(cgImage: sheet(scene, size.width / size.height)), extent = still.extent
        let ground = still.transformed(by: CGAffineTransform(scaleX: size.width / extent.width, y: size.height / extent.height)).clampedToExtent().cropped(to: frame)
        switch scene {
        case .studio, .sunset: return ground
        case .night: return stars(ground, frame, side, time)
        case .neon: return glows(ground, frame, time, [(0xFF2E9A, 0.24, 0.62, 0.62), (0x18D6FF, 0.8, 0.4, 0.6), (0x7A3CFF, 0.5, 0.06, 0.55)], 0.9)
        case .lights: return wander(ground, frame, side, time, 26, 0.045...0.16, 0.012, [0xFFD08A, 0xFF9F6B, 0xFFF1D0, 0xF7A8C8], disc)
        case .clouds: return drift(ground, frame, side, time)
        case .rays: return rays(ground, frame, time)
        case .hearts: return rise(ground, frame, side, time)
        }
    }

    // MARK: What stands still

    private static let lock = NSLock()
    private static var sheets: [String: CGImage] = [:]

    /// Small: there are only soft colors on it.
    private static func sheet(_ scene: Scene, _ ratio: CGFloat) -> CGImage {
        let wide = max(0.3, min(ratio, 3.4)), size = wide > 1 ? CGSize(width: (900 * wide).rounded(), height: 900) : CGSize(width: 900, height: (900 / wide).rounded()), name = "\(scene.rawValue) \(Int(size.width))x\(Int(size.height))"
        if let known = lock.withLock({ sheets[name] }) { return known }
        let image = drawn(size) { context in draw(scene, context, size) }
        lock.withLock {
            if sheets.count > 12 { sheets = [:] }
            sheets[name] = image
        }
        return image
    }

    private static func drawn(_ size: CGSize, _ body: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: max(1, Int(size.width)), height: max(1, Int(size.height)), bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(context)
        return context.makeImage()!
    }

    private static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        let parts = Tone(hex).parts
        return CGColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: alpha)
    }

    private static func gradient(_ colors: [(UInt32, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: Picture.sRGB, colors: colors.map { color($0.0) } as CFArray, locations: colors.map(\.1))!
    }

    private static func draw(_ scene: Scene, _ context: CGContext, _ size: CGSize) {
        func down(_ colors: [(UInt32, CGFloat)]) { context.drawLinearGradient(gradient(colors), start: CGPoint(x: 0, y: size.height), end: .zero, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
        func round(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ colors: [(UInt32, CGFloat, CGFloat)]) {
            let shades = CGGradient(colorsSpace: Picture.sRGB, colors: colors.map { color($0.0, $0.1) } as CFArray, locations: colors.map(\.2))!, middle = CGPoint(x: x * size.width, y: y * size.height)
            context.drawRadialGradient(shades, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: radius * max(size.width, size.height), options: [])
        }
        /// Hills from edge to edge.
        func hills(_ height: CGFloat, _ wave: CGFloat, _ start: CGFloat, _ hex: UInt32) {
            let path = CGMutablePath(), steps = 80
            path.move(to: .zero)
            for step in 0...steps {
                let share = CGFloat(step) / CGFloat(steps), bend = sin(share * 5.1 + start) * 0.6 + sin(share * 11.7 + start * 2.3) * 0.28 + sin(share * 23 + start) * 0.08
                path.addLine(to: CGPoint(x: share * size.width, y: size.height * (height + wave * bend)))
            }
            path.addLine(to: CGPoint(x: size.width, y: 0))
            path.closeSubpath()
            context.addPath(path)
            context.setFillColor(color(hex))
            context.fillPath()
        }
        switch scene {
        case .studio:
            down([(0xDFE2E8, 0), (0xC3C8D2, 0.68), (0x9EA4B1, 0.72), (0xC9CDD6, 1)])
            round(0.5, 0.62, 0.72, [(0xFFFFFF, 0.85, 0), (0xFFFFFF, 0, 1)])
        case .sunset:
            down([(0x2B2660, 0), (0x7B3F8C, 0.34), (0xE0637A, 0.6), (0xFFA45C, 0.76), (0xFFD48A, 0.9)])
            round(0.62, 0.3, 0.5, [(0xFFE9B0, 0.95, 0), (0xFFC070, 0.45, 0.3), (0xFF8A5C, 0, 1)])
            round(0.62, 0.3, 0.075, [(0xFFF8E0, 1, 0), (0xFFF0C8, 1, 0.9), (0xFFE9B0, 0, 1)])
            hills(0.24, 0.05, 0.4, 0x9A4A78)
            hills(0.17, 0.045, 2.1, 0x5C3266)
            hills(0.09, 0.04, 4, 0x2C1C46)
        case .night:
            down([(0x070817, 0), (0x15143A, 0.5), (0x3A2060, 0.82), (0x6E3A7C, 1)])
            round(0.76, 0.78, 0.34, [(0xF6E7FF, 0.42, 0), (0xC9A6F0, 0.12, 0.45), (0xC9A6F0, 0, 1)])
            round(0.76, 0.78, 0.075, [(0xFFFDF6, 1, 0), (0xF3E8F6, 1, 0.93), (0xF3E8F6, 0, 1)])
            hills(0.13, 0.05, 1.2, 0x1B1236)
            hills(0.06, 0.04, 3.3, 0x0C0A20)
        case .neon: down([(0x140A2C, 0), (0x0B0718, 1)])
        case .lights: down([(0x2A1430, 0), (0x140A1C, 0.6), (0x3A1C26, 1)])
        case .clouds: down([(0x3E8FE0, 0), (0x86C2F5, 0.55), (0xDDF0FF, 1)])
        case .rays: down([(0xFF5C8A, 0), (0xFF5C8A, 1)])
        case .hearts:
            down([(0xFFB3D1, 0), (0xFF8FBE, 0.6), (0xF46BA6, 1)])
            round(0.5, 0.6, 0.7, [(0xFFFFFF, 0.5, 0), (0xFFFFFF, 0, 1)])
        }
    }

    // MARK: What moves

    /// The same number for the same place, and it looks like chance.
    private static func chance(_ number: Int) -> CGFloat {
        let value = sin(Double(number) * 12.9898) * 43758.5453
        return CGFloat(value - value.rounded(.down))
    }

    private static func turned(_ value: CGFloat) -> CGFloat { value - value.rounded(.down) }

    private static func circle(_ hex: UInt32, _ alpha: CGFloat, _ middle: CGPoint, _ radius: CGFloat, _ inner: CGFloat = 0) -> CIImage {
        let parts = Tone(hex).parts
        return CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(cgPoint: middle), "inputRadius0": radius * inner, "inputRadius1": radius,
                                                               "inputColor0": CIColor(red: parts[0], green: parts[1], blue: parts[2], alpha: alpha), "inputColor1": CIColor(red: parts[0], green: parts[1], blue: parts[2], alpha: 0)])?.outputImage?
            .cropped(to: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)) ?? CIImage()
    }

    private static func stars(_ ground: CIImage, _ frame: CGRect, _ side: CGFloat, _ time: Double) -> CIImage {
        (0..<54).reduce(ground) { picture, number in
            let bright = 0.35 + 0.65 * (0.5 + 0.5 * sin(CGFloat(time) * (0.7 + chance(number + 400) * 1.6) + chance(number + 300) * 6.28)), radius = side * (0.0022 + 0.004 * chance(number + 200))
            return circle(0xFFFFFF, bright, CGPoint(x: chance(number) * frame.width, y: (0.24 + 0.76 * chance(number + 100)) * frame.height), radius, 0.25).composited(over: picture)
        }.cropped(to: frame)
    }

    /// Large soft lights that breathe and move a little.
    private static func glows(_ ground: CIImage, _ frame: CGRect, _ time: Double, _ lights: [(hex: UInt32, x: CGFloat, y: CGFloat, radius: CGFloat)], _ strength: CGFloat) -> CIImage {
        lights.enumerated().reduce(ground) { picture, item in
            let (number, light) = item, way = CGFloat(time) * 0.35 + CGFloat(number) * 2.1, large = max(frame.width, frame.height)
            let middle = CGPoint(x: (light.x + 0.07 * sin(way)) * frame.width, y: (light.y + 0.06 * cos(way * 1.3)) * frame.height)
            return circle(light.hex, strength * (0.82 + 0.18 * sin(way * 1.7)), middle, light.radius * large).cropped(to: frame).applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: picture])
        }.cropped(to: frame)
    }

    /// A light that is far out of focus: an even disc with a soft edge.
    private static func disc(_ hex: UInt32, _ alpha: CGFloat, _ middle: CGPoint, _ radius: CGFloat) -> CIImage { circle(hex, alpha, middle, radius, 0.86) }

    private static func wander(_ ground: CIImage, _ frame: CGRect, _ side: CGFloat, _ time: Double, _ count: Int, _ sizes: ClosedRange<CGFloat>, _ speed: CGFloat, _ colors: [UInt32], _ one: (UInt32, CGFloat, CGPoint, CGFloat) -> CIImage) -> CIImage {
        (0..<count).reduce(ground) { picture, number in
            let radius = side * (sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * chance(number + 50)), way = CGFloat(time) * speed * (0.4 + chance(number + 70))
            let x = turned(chance(number) + way) * (frame.width + 2 * radius) - radius, y = chance(number + 90) * frame.height + sin(CGFloat(time) * 0.4 + CGFloat(number)) * radius * 0.4
            let light = one(colors[number % colors.count], 0.12 + 0.3 * chance(number + 30) * (0.75 + 0.25 * sin(CGFloat(time) * 0.8 + CGFloat(number) * 1.7)), CGPoint(x: x, y: y), radius).cropped(to: frame)
            return light.extent.isEmpty ? picture : light.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: picture])
        }.cropped(to: frame)
    }

    /// Clouds that go by: each of them is a few soft balls.
    private static func drift(_ ground: CIImage, _ frame: CGRect, _ side: CGFloat, _ time: Double) -> CIImage {
        (0..<7).reduce(ground) { picture, number in
            let large = side * (0.14 + 0.16 * chance(number + 11)), room = large * 3.4, way = turned(chance(number) + CGFloat(time) * (0.006 + 0.008 * chance(number + 21)))
            let middle = CGPoint(x: way * (frame.width + 2 * room) - room, y: frame.height * (0.3 + 0.66 * chance(number + 31)))
            return (0..<6).reduce(picture) { picture, ball in
                let share = CGFloat(ball) / 5 - 0.5, radius = large * (1.1 - abs(share) * 1.1) * (0.85 + 0.3 * chance(number * 7 + ball))
                let piece = circle(0xFFFFFF, 0.62, CGPoint(x: middle.x + share * large * 3.6, y: middle.y + radius * 0.35), radius, 0.12).cropped(to: frame)
                return piece.extent.isEmpty ? picture : piece.composited(over: picture)
            }
        }.cropped(to: frame)
    }

    /// Rays around the middle that turn slowly, as behind a prize.
    private static func rays(_ ground: CIImage, _ frame: CGRect, _ time: Double) -> CIImage {
        let side: CGFloat = 1400, image: CGImage
        if let known = lock.withLock({ sheets["rays wheel"] }) { image = known } else {
            image = drawn(CGSize(width: side, height: side)) { context in
                context.translateBy(x: side / 2, y: side / 2)
                context.setFillColor(color(0xFFC1D4))
                for ray in 0..<14 {
                    let from = CGFloat(ray) * .pi / 7
                    context.move(to: .zero)
                    context.addArc(center: .zero, radius: side, startAngle: from, endAngle: from + .pi / 14, clockwise: false)
                    context.closePath()
                }
                context.fillPath()
            }
            lock.withLock { sheets["rays wheel"] = image }
        }
        let far = hypot(frame.width, frame.height) * 1.04, middle = CGPoint(x: frame.midX, y: frame.height * 0.52)
        let wheel = CIImage(cgImage: image).transformed(by: CGAffineTransform(translationX: -side / 2, y: -side / 2).concatenating(CGAffineTransform(rotationAngle: CGFloat(time) * 0.22)).concatenating(CGAffineTransform(scaleX: far / side * 1.2, y: far / side * 1.2)).concatenating(CGAffineTransform(translationX: middle.x, y: middle.y))).cropped(to: frame)
        return circle(0xFFFFFF, 0.75, middle, far * 0.42).cropped(to: frame).composited(over: wheel.composited(over: ground)).cropped(to: frame)
    }

    /// Hearts that rise and sway.
    private static func rise(_ ground: CIImage, _ frame: CGRect, _ side: CGFloat, _ time: Double) -> CIImage {
        let edge: CGFloat = 240, image: CGImage
        if let known = lock.withLock({ sheets["heart"] }) { image = known } else {
            image = drawn(CGSize(width: edge, height: edge)) { context in
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 120, y: 34))
                path.addCurve(to: CGPoint(x: 24, y: 152), control1: CGPoint(x: 70, y: 74), control2: CGPoint(x: 24, y: 104))
                path.addCurve(to: CGPoint(x: 120, y: 172), control1: CGPoint(x: 24, y: 214), control2: CGPoint(x: 98, y: 222))
                path.addCurve(to: CGPoint(x: 216, y: 152), control1: CGPoint(x: 142, y: 222), control2: CGPoint(x: 216, y: 214))
                path.addCurve(to: CGPoint(x: 120, y: 34), control1: CGPoint(x: 216, y: 104), control2: CGPoint(x: 170, y: 74))
                context.addPath(path)
                context.setFillColor(color(0xFFFFFF))
                context.fillPath()
            }
            lock.withLock { sheets["heart"] = image }
        }
        let heart = CIImage(cgImage: image)
        return (0..<22).reduce(ground) { picture, number in
            let size = side * (0.05 + 0.13 * chance(number + 5)), way = turned(chance(number + 60) + CGFloat(time) * (0.05 + 0.07 * chance(number + 25)))
            let x = chance(number) * frame.width + sin(CGFloat(time) * 0.9 + CGFloat(number) * 2.4) * size * 0.3, y = way * (frame.height + 2 * size) - size, turn = 0.3 * sin(CGFloat(time) * 0.7 + CGFloat(number))
            let piece = heart.transformed(by: CGAffineTransform(translationX: -edge / 2, y: -edge / 2).concatenating(CGAffineTransform(rotationAngle: turn)).concatenating(CGAffineTransform(scaleX: size / edge, y: size / edge)).concatenating(CGAffineTransform(translationX: x, y: y))).cropped(to: frame)
            guard !piece.extent.isEmpty else { return picture }
            return piece.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.25 + 0.5 * chance(number + 45))]).composited(over: picture)
        }.cropped(to: frame)
    }
}
