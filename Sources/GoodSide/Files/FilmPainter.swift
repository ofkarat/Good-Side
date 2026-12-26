// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage

/// What is painted on the frames of a video, from the first to the last.
final class FilmOrder: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false, containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    fileprivate let track: CMPersistentTrackID
    fileprivate let turn: CGImagePropertyOrientation
    /// Another video that plays behind somebody.
    fileprivate let behind: (track: CMPersistentTrackID, turn: CGImagePropertyOrientation)?
    fileprivate let size: CGSize
    fileprivate let colors: [CFString: String]
    fileprivate let paint: @Sendable (CIImage, CIImage?, Double) -> CIImage

    /// "turn": how the frames have to be turned to stand upright. "size": how large they are then, before they are painted. "colors": those of the
    /// painted frames, as Core Video names them.
    init(track: CMPersistentTrackID, turn: CGImagePropertyOrientation, behind: (track: CMPersistentTrackID, turn: CGImagePropertyOrientation)?, size: CGSize, length: Double, colors: [CFString: String],
         paint: @escaping @Sendable (CIImage, CIImage?, Double) -> CIImage) {
        (self.track, self.turn, self.behind, self.size, self.colors, self.paint) = (track, turn, behind, size, colors, paint)
        // The sound may be longer than the pictures.
        timeRange = CMTimeRange(start: .zero, end: CMTime(seconds: length + 3600, preferredTimescale: 600))
        requiredSourceTrackIDs = ([track] + [behind?.track].compactMap { $0 }).map { NSNumber(value: $0) }
    }
}

/// Paints every frame, in the player and on the way into the copy. AVFoundation could call a filter instead, but on macOS 27 every frame
/// painted that way leaves half a megabyte behind in the memory, and each next one takes longer.
class FilmPainter: NSObject, AVVideoCompositing {
    private let queue = DispatchQueue(label: "com.ofkarat.goodside.film", qos: .userInitiated), lock = NSLock()
    /// How often everything that waited was called off.
    private var era = 0

    fileprivate class var formats: [OSType] { [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange] }

    private static func attributes(_ formats: [OSType]) -> [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: formats, kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: String]()]
    }

    var sourcePixelBufferAttributes: [String: any Sendable]? { Self.attributes(Self.formats) }
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] { Self.attributes([Self.formats[0]]) }
    var supportsWideColorSourceFrames: Bool { true }
    var supportsHDRSourceFrames: Bool { true }

    func renderContextChanged(_ context: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        let mine = lock.withLock { era }
        queue.async { [self] in
            autoreleasepool {
                guard lock.withLock({ era }) == mine else { return request.finishCancelledRequest() }
                if let painted = Self.painted(request) { request.finish(withComposedVideoFrame: painted) } else { request.finish(with: WorkFailure.unreadable) }
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() { lock.withLock { era += 1 } }

    private static func painted(_ request: AVAsynchronousVideoCompositionRequest) -> CVPixelBuffer? {
        guard let order = request.videoCompositionInstruction as? FilmOrder, let target = request.renderContext.newPixelBuffer() else { return nil }
        let frame = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(target), height: CVPixelBufferGetHeight(target)), source = request.sourceFrame(byTrackID: order.track)
        // Before the painting: Core Image takes the colors from here.
        CVBufferSetAttachments(target, order.colors as CFDictionary, .shouldPropagate)
        if let source {
            for key in [kCVImageBufferMasteringDisplayColorVolumeKey, kCVImageBufferContentLightLevelInfoKey, kCVImageBufferAmbientViewingEnvironmentKey] {
                if let light = CVBufferCopyAttachment(source, key, nil) { CVBufferSetAttachment(target, key, light, .shouldPropagate) }
            }
        }
        let own = CGRect(origin: .zero, size: order.size), picture = source.map { upright(CIImage(cvPixelBuffer: $0), order.turn, own) } ?? CIImage(color: .black).cropped(to: own)
        let film = order.behind.flatMap { behind in request.sourceFrame(byTrackID: behind.track).map { CIImage(cvPixelBuffer: $0).oriented(behind.turn) } }
        let space = CVImageBufferCreateColorSpaceFromAttachments(order.colors as CFDictionary)?.takeRetainedValue() ?? Picture.sRGB
        var painted = order.paint(picture, film, request.compositionTime.seconds)
        // The painted picture may be larger than the frame it goes into, as for a GIF.
        if painted.extent != frame, painted.extent.width > 0, painted.extent.height > 0, !painted.extent.isInfinite {
            painted = painted.transformed(by: CGAffineTransform(translationX: -painted.extent.minX, y: -painted.extent.minY).concatenating(CGAffineTransform(scaleX: frame.width / painted.extent.width, y: frame.height / painted.extent.height)))
        }
        // A video has no clear places: they become black.
        Picture.context.render(painted.composited(over: CIImage(color: .black).cropped(to: frame)), to: target, bounds: frame, colorSpace: space)
        return target
    }

    /// Upright, from the point zero and as large as it is shown: the points of a video are not always square.
    private static func upright(_ picture: CIImage, _ turn: CGImagePropertyOrientation, _ frame: CGRect) -> CIImage {
        let turned = turn == .up ? picture : picture.oriented(turn), own = turned.extent
        guard own != frame, own.width > 0, own.height > 0 else { return turned }
        let share = frame.width / own.width
        if share < 0.75 {
            // Much smaller: every point is made of all those under it.
            let small = turned.transformed(by: CGAffineTransform(translationX: -own.minX, y: -own.minY)).applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: frame.height / own.height, kCIInputAspectRatioKey: frame.width / own.width / (frame.height / own.height)])
            return small.clampedToExtent().cropped(to: frame)
        }
        return turned.transformed(by: CGAffineTransform(scaleX: frame.width / own.width, y: frame.height / own.height).translatedBy(x: -own.minX, y: -own.minY)).cropped(to: frame)
    }
}

/// For videos that are brighter than usual: ten bits for a color.
final class DeepFilmPainter: FilmPainter {
    fileprivate override class var formats: [OSType] { [kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange] }
}
