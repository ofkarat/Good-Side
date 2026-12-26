// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import Vision

/// Tells what a picture is about from everything behind it. The answer is a mask: what stays is red, the background is black.
enum Ground {
    /// In a photo: a person, a cat or a cup, whatever is in front. Nil: there is nothing of the kind.
    static func mask(of photo: CIImage) -> CIImage? {
        guard let image = Picture.drawn(Picture.reduced(photo, to: 2048)) else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        guard let found = request.results?.first, let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        return fitted(buffer, photo.extent)
    }

    /// A quick look: whether there is anybody at all, even bent so that nothing else tells it.
    static func holdsPeople(_ image: CGImage) -> Bool {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .fast
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { return false }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let start = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return false }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), line = CVPixelBufferGetBytesPerRow(buffer)
        var count = 0
        for y in 0..<height { for x in 0..<width where start[y * line + x] > 150 { count += 1 } }
        return Double(count) > 0.02 * Double(width * height)
    }

    static func nothing(_ frame: CGRect) -> CIImage { CIImage(color: .black).cropped(to: frame) }

    /// As large as the picture it belongs to. The numbers are shares, not a color, so they are taken as they are.
    fileprivate static func fitted(_ buffer: CVPixelBuffer, _ frame: CGRect) -> CIImage {
        let mask = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        return mask.clampedToExtent().transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY).scaledBy(x: frame.width / mask.extent.width, y: frame.height / mask.extent.height)).cropped(to: frame)
    }
}

/// Finds the people in the frames of a video, one after another. What it has seen a moment ago helps with the next frame, so the edge does not tremble.
final class PeopleFinder: @unchecked Sendable {
    private let lock = NSLock(), isExact: Bool
    private var request: VNGeneratePersonSegmentationRequest, handler = VNSequenceRequestHandler()
    private var last: (time: Double, frame: CGRect, mask: CIImage)?

    /// "isExact": for the copy, where it may take longer.
    init(isExact: Bool) {
        self.isExact = isExact
        request = Self.request(isExact)
    }

    private static func request(_ isExact: Bool) -> VNGeneratePersonSegmentationRequest {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = isExact ? .accurate : .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }

    func mask(of frame: CIImage, at time: Double) -> CIImage {
        lock.withLock {
            if let last, last.time == time, last.frame == frame.extent { return last.mask }
            // Somewhere else in the video everything is new.
            if let last, time < last.time || time > last.time + 0.4 { (request, handler) = (Self.request(isExact), VNSequenceRequestHandler()) }
            try? handler.perform([request], on: Picture.reduced(frame, to: isExact ? 1920 : 1024))
            let mask = request.results?.first.map { Ground.fitted($0.pixelBuffer, frame.extent) } ?? Ground.nothing(frame.extent)
            last = (time, frame.extent, mask)
            return mask
        }
    }
}

/// Puts something else behind whoever is in the picture.
enum GroundPainter {
    /// "mask": nil when nobody is there. "film": the frame of the user's own video that plays behind this one.
    static func paint(_ stand: Stand, at time: Double, on picture: CIImage, mask: CIImage?, film: CIImage? = nil) -> CIImage {
        let frame = picture.extent, backdrop = stand.backdrop, side = (frame.width * frame.height).squareRoot()
        guard side > 1, !stand.isMissing else { return picture }
        // Without anybody to stand in front of it, only the old background can be out of focus: everything is.
        guard let mask = mask ?? (backdrop.kind == .fog ? Ground.nothing(frame) : nil) else { return picture }
        let soft = edge(mask, backdrop, side, frame)
        let behind: CIImage
        switch backdrop.kind {
        case .fog: behind = fog(picture, soft, backdrop, frame)
        case .clear: behind = CIImage(color: .clear).cropped(to: frame)
        case .color:
            let parts = Tone(backdrop.color).parts
            behind = CIImage(color: CIColor(red: parts[0], green: parts[1], blue: parts[2])).cropped(to: frame)
        case .scene: behind = ScenePainter.paint(backdrop.scene, frame.size, at: time).transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY))
        case .own: behind = (film ?? stand.picture).map { filling($0, frame) } ?? CIImage(color: .black).cropped(to: frame)
        }
        return picture.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: behind, kCIInputMaskImageKey: soft]).cropped(to: frame)
    }

    /// The edge of whoever stands there, as far out and as soft as the user wants it.
    private static func edge(_ mask: CIImage, _ backdrop: Backdrop, _ side: CGFloat, _ frame: CGRect) -> CIImage {
        // A little inside the edge from the beginning: there the old background still shines through.
        let middle = 0.57 - backdrop.edge / 100 * 0.34, blur = side * (0.0011 + abs(backdrop.edge) / 100 * 0.0035 + backdrop.softness / 100 * 0.0016)
        // Whatever surely belongs to somebody stays whole, and whatever surely does not is gone.
        let steep = max(1 / (0.12 + backdrop.softness / 100 * 0.75), 0.52 / (1 - middle), 0.52 / middle)
        return mask.clampedToExtent().applyingGaussianBlur(sigma: blur).cropped(to: frame)
            .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: steep, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0.5 - middle * steep, y: 0, z: 0, w: 0)]).applyingFilter("CIColorClamp")
    }

    /// Whoever stands in front is cut out first, or a glow of the same color would be left around.
    private static func fog(_ picture: CIImage, _ mask: CIImage, _ backdrop: Backdrop, _ frame: CGRect) -> CIImage {
        let cut = CIImage(color: .clear).cropped(to: frame).applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: picture, kCIInputMaskImageKey: mask])
        let radius = pow(max(0.05, backdrop.strength / 100), 1.3) * 0.05 * (frame.width * frame.height).squareRoot(), less = max(1, radius / 3.2)
        return cut.clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: 1 / less, kCIInputAspectRatioKey: 1]).applyingGaussianBlur(sigma: radius / less)
            .transformed(by: CGAffineTransform(scaleX: less, y: less)).cropped(to: frame)
            .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
    }

    /// As large as needed to leave no empty place, and cut evenly at both sides.
    static func filling(_ picture: CIImage, _ frame: CGRect) -> CIImage {
        let own = picture.extent
        guard own.width > 0, own.height > 0 else { return CIImage(color: .black).cropped(to: frame) }
        let share = max(frame.width / own.width, frame.height / own.height)
        let sized = share < 0.6 ? picture.transformed(by: CGAffineTransform(translationX: -own.minX, y: -own.minY)).applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: share, kCIInputAspectRatioKey: 1])
            : picture.transformed(by: CGAffineTransform(translationX: -own.minX, y: -own.minY).concatenating(CGAffineTransform(scaleX: share, y: share)))
        return sized.transformed(by: CGAffineTransform(translationX: frame.midX - own.width * share / 2, y: frame.midY - own.height * share / 2)).cropped(to: frame)
    }
}
