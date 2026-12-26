// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage

/// Gives a picture another look. The preview and the saved file both come through here.
enum RemixPainter {
    /// "time": what moves in a look, like grain, is different in every frame. "isBright": the picture has more light than white.
    static func paint(_ remix: Remix, at time: Double, on picture: CIImage, isBright: Bool = false) -> CIImage {
        guard remix.changesColors, !picture.extent.isInfinite, picture.extent.width > 1 else { return picture }
        let frame = picture.extent, share = min(max(remix.strength / 100, 0), 1), effect = remix.effect, tuning = remix.tuning, side = min(frame.width, frame.height)
        var picture = picture
        if tuning.sharpness > 0 {
            picture = picture.clampedToExtent().applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: max(1, side * 0.0016), kCIInputIntensityKey: tuning.sharpness / 100 * 1.6]).cropped(to: frame)
        }
        if tuning.changesColors { picture = Self.colors(tuning).apply(to: picture, share: 1, keepsBrightest: isBright) }
        if share > 0 {
            if effect == .tape { picture = apart(picture, side * 0.004 * share) }
            if let colors = effect.colors { picture = colors.apply(to: picture, share: share, keepsBrightest: isBright) }
            if effect.glow > 0 { picture = glow(picture, effect.glow * share, side) }
            if effect == .flare { picture = flare(picture, share) }
            if effect == .tape { picture = lines(picture, share, time) }
        }
        let shade = max(effect.shade * share, tuning.shade / 100)
        if shade > 0 { picture = shaded(picture, shade) }
        let grain = max(effect.grain * share, tuning.grain / 100)
        if grain > 0 { picture = grained(picture, grain, time) }
        return picture.cropped(to: frame)
    }

    /// The sliders in the numbers of a look.
    static func colors(_ tuning: Tuning) -> ColorRecipe {
        let color = tuning.color / 100
        return ColorRecipe(saturation: color < 0 ? 1 + color : 1 + color * 0.6, vibrance: max(0, color) * 0.5, contrast: tuning.contrast / 100 * (tuning.contrast < 0 ? 0.6 : 0.85), light: tuning.light / 100 * 0.75, warmth: tuning.warmth / 100 * 0.85)
    }

    // MARK: Over the picture

    /// Bright places shine over their edges.
    private static func glow(_ picture: CIImage, _ share: Double, _ side: CGFloat) -> CIImage {
        let small = 1 / max(1, side / 540), soft = picture.clampedToExtent().transformed(by: CGAffineTransform(scaleX: small, y: small)).applyingGaussianBlur(sigma: side * small * 0.022)
            .transformed(by: CGAffineTransform(scaleX: 1 / small, y: 1 / small)).cropped(to: picture.extent)
        return faint(soft, 0.62 * share).applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: picture]).cropped(to: picture.extent)
    }

    /// The corners are darker.
    private static func shaded(_ picture: CIImage, _ share: Double) -> CIImage {
        let frame = picture.extent, far = hypot(frame.width, frame.height) / 2
        guard let circle = CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(x: 0, y: 0), "inputRadius0": 42, "inputRadius1": 100,
                                                                           "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 0), "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0.78 * share)])?.outputImage else { return picture }
        // As wide and as high as the picture itself.
        let across = 1 + (frame.width / far - 1.414) * 0.35, down = 1 + (frame.height / far - 1.414) * 0.35
        return circle.transformed(by: CGAffineTransform(translationX: frame.midX, y: frame.midY).scaledBy(x: far / 100 * across, y: far / 100 * down)).cropped(to: frame).composited(over: picture)
    }

    /// The grain of a film. It stands still in no two frames.
    private static func grained(_ picture: CIImage, _ share: Double, _ time: Double) -> CIImage {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return picture }
        let frame = picture.extent, size = max(1, min(frame.width, frame.height) / 900), number = Double(Int(time * 24))
        let away = CGAffineTransform(translationX: CGFloat((number * 131.7).truncatingRemainder(dividingBy: 997)), y: CGFloat((number * 71.3).truncatingRemainder(dividingBy: 787)))
        // Gray around the middle: it makes some points lighter and others darker.
        let gray = noise.transformed(by: away.concatenating(CGAffineTransform(scaleX: size, y: size))).settingAlphaOne(in: frame).cropped(to: frame)
            .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0, y: 1, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 1, z: 0, w: 0)])
        return faint(gray, 0.3 * share).applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: picture]).cropped(to: frame)
    }

    /// Red and blue do not quite meet, as on an old television.
    private static func apart(_ picture: CIImage, _ far: CGFloat) -> CIImage {
        func only(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ shift: CGFloat) -> CIImage {
            picture.clampedToExtent().transformed(by: CGAffineTransform(translationX: shift, y: 0)).cropped(to: picture.extent)
                .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: red, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: green, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: blue, w: 0)])
        }
        return only(1, 0, 0, far).applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: only(0, 1, 0, 0)])
            .applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: only(0, 0, 1, -far)]).cropped(to: picture.extent)
    }

    /// The lines of a television, and a lighter one that wanders over them.
    private static func lines(_ picture: CIImage, _ share: Double, _ time: Double) -> CIImage {
        let frame = picture.extent, width = max(1.5, min(frame.width, frame.height) / 240), dark = CIColor(red: 0, green: 0, blue: 0, alpha: 0.2 * share), clear = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        let stripes = CIFilter(name: "CIStripesGenerator", parameters: ["inputCenter": CIVector(x: 0, y: 0), "inputColor0": dark, "inputColor1": clear, kCIInputWidthKey: width, kCIInputSharpnessKey: 0.4])?.outputImage?
            .transformed(by: CGAffineTransform(rotationAngle: .pi / 2)).cropped(to: frame)
        let high = frame.height * 0.16, place = frame.maxY + high - CGFloat((time / 5).truncatingRemainder(dividingBy: 1)) * (frame.height + 2 * high), white = CIColor(red: 1, green: 1, blue: 1, alpha: 0.1 * share), none = CIColor(red: 1, green: 1, blue: 1, alpha: 0)
        func half(_ from: CGFloat, _ to: CGFloat) -> CIImage? {
            CIFilter(name: "CISmoothLinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: from), "inputPoint1": CIVector(x: 0, y: to), "inputColor0": white, "inputColor1": none])?.outputImage?
                .cropped(to: CGRect(x: frame.minX, y: min(from, to), width: frame.width, height: abs(to - from))).cropped(to: frame)
        }
        var picture = stripes?.composited(over: picture) ?? picture
        for part in [half(place, place + high), half(place, place - high)] { if let part, !part.extent.isEmpty { picture = part.composited(over: picture) } }
        return picture.cropped(to: frame)
    }

    /// Light that has found its way into the camera.
    private static func flare(_ picture: CIImage, _ share: Double) -> CIImage {
        let frame = picture.extent, large = max(frame.width, frame.height)
        func light(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ strength: Double) -> CIImage? {
            CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(x: frame.minX + x * frame.width, y: frame.minY + y * frame.height), "inputRadius0": 0, "inputRadius1": radius * large,
                                                            "inputColor0": CIColor(red: red, green: green, blue: blue, alpha: strength * share), "inputColor1": CIColor(red: red, green: green, blue: blue, alpha: 0)])?.outputImage?.cropped(to: frame)
        }
        return [light(1.04, 0.92, 0.72, 1, 0.42, 0.12, 0.85), light(-0.06, 0.2, 0.42, 1, 0.24, 0.3, 0.5), light(0.86, 1.05, 0.36, 1, 0.82, 0.42, 0.7)].compactMap { $0 }
            .reduce(picture) { $1.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: $0]) }.cropped(to: frame)
    }

    /// The same picture, but not so strong.
    private static func faint(_ picture: CIImage, _ share: Double) -> CIImage {
        picture.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: share)])
    }
}
