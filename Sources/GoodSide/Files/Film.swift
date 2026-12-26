// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage

/// A video as the player and the writer take it: all of it or a part, at its own speed or another one, and with a second video behind it.
struct Film: @unchecked Sendable {
    let video: VideoFile
    /// The file itself, or what was put together from it.
    let asset: AVAsset
    let track: AVAssetTrack
    /// All tracks with pictures: what plays behind somebody too.
    let pictures: [AVAssetTrack]
    let sounds: [AVAssetTrack]
    /// The user's own video that plays behind somebody.
    private let behind: (track: CMPersistentTrackID, turn: CGImagePropertyOrientation)?
    /// The moment of the file that is shown first, and how much of it goes by in a second.
    private let start: Double, speed: Double
    /// In seconds.
    let length: Double
    /// The sound can go over as it is.
    let isWhole: Bool
    /// The files it was put together from: AVFoundation reads them all the time.
    private let sources: [AVAsset]

    /// "speed": 1 is that of the file.
    init(_ video: VideoFile, behind other: AVURLAsset? = nil, cut: Cut? = nil, speed: Double = 1) async throws {
        self.video = video
        let sounds = try await video.asset.loadTracks(withMediaType: .audio)
        guard other != nil || cut != nil || abs(speed - 1) > 0.005 else {
            (asset, track, pictures, self.sounds, behind, start, self.speed, length, isWhole, sources) = (video.asset, video.track, [video.track], sounds, nil, 0, 1, video.length, true, [])
            return
        }
        let whole = AVMutableComposition(), duration = try await video.asset.load(.duration), all = CMTimeRange(start: .zero, duration: duration)
        guard let main = whole.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw WorkFailure.unreadable }
        try main.insertTimeRange(all, of: video.track, at: .zero)
        for sound in sounds {
            let own = whole.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            try own?.insertTimeRange(all, of: sound, at: .zero)
        }
        var behind: (track: CMPersistentTrackID, turn: CGImagePropertyOrientation)?
        if let other, let source = try await other.loadTracks(withMediaType: .video).first, let own = whole.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let range = try await source.load(.timeRange), way = try await source.load(.preferredTransform)
            // A short one begins again and again.
            var now = CMTime.zero
            while range.duration.seconds > 0.05, now < duration {
                let piece = CMTimeRange(start: range.start, duration: CMTimeMinimum(range.duration, duration - now))
                try own.insertTimeRange(piece, of: source, at: now)
                now = now + piece.duration
            }
            behind = (own.trackID, VideoFile.turn(way))
        }
        if let cut {
            let scale: CMTimeScale = 60_000, from = CMTime(seconds: max(0, cut.start), preferredTimescale: scale), to = CMTimeMinimum(CMTime(seconds: cut.end, preferredTimescale: scale), duration)
            if to < duration { whole.removeTimeRange(CMTimeRange(start: to, end: duration)) }
            if from > .zero { whole.removeTimeRange(CMTimeRange(start: .zero, end: from)) }
        }
        let rest = try await whole.load(.duration)
        if abs(speed - 1) > 0.005 { whole.scaleTimeRange(CMTimeRange(start: .zero, duration: rest), toDuration: CMTimeMultiplyByFloat64(rest, multiplier: 1 / speed)) }
        let (images, audio) = (try await whole.loadTracks(withMediaType: .video), try await whole.loadTracks(withMediaType: .audio))
        (asset, track, pictures, self.sounds, self.behind, start, self.speed, length, isWhole) = (whole, main, images, audio, behind, cut?.start ?? 0, speed, rest.seconds / speed, false)
        sources = [video.asset] + [other].compactMap { $0 }
    }

    /// "paint": gets every frame upright, that of the video behind it, and the moment of the file. "size": of the painted frame. "share": how
    /// large the frames are before they are painted. "rate": frames in a second, if they are not to come as they do in the file.
    func composition(_ size: CGSize, share: Double = 1, rate: Double? = nil, isPlain: Bool = false, _ paint: @escaping @Sendable (CIImage, CIImage?, Double) -> CIImage) -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition(), colors = isPlain ? VideoFile.plainColors : video.colors, start = start, speed = speed
        composition.customVideoCompositorClass = video.isHDR && !isPlain ? DeepFilmPainter.self : FilmPainter.self
        let own = CGSize(width: max(2, (video.size.width * share).rounded()), height: max(2, (video.size.height * share).rounded()))
        composition.instructions = [FilmOrder(track: track.trackID, turn: video.turn, behind: behind, size: own, length: length, colors: [
            kCVImageBufferColorPrimariesKey: colors.primaries, kCVImageBufferTransferFunctionKey: colors.light, kCVImageBufferYCbCrMatrixKey: colors.matrix,
        ]) { paint($0, $1, start + $2 * speed) }]
        composition.renderSize = CGSize(width: max(2, size.width.rounded()), height: max(2, size.height.rounded()))
        composition.frameDuration = CMTime(seconds: 1 / (rate ?? min(60, video.rate * speed)), preferredTimescale: 60_000)
        // Every frame stays at its own time, even when they do not come evenly.
        composition.sourceTrackIDForFrameTiming = rate == nil && speed == 1 ? track.trackID : kCMPersistentTrackID_Invalid
        composition.colorPrimaries = colors.primaries
        composition.colorTransferFunction = colors.light
        composition.colorYCbCrMatrix = colors.matrix
        return composition
    }
}

extension Recipe {
    /// What is painted on every frame of a video. "people": finds them, and remembers them from frame to frame.
    func painting(_ layer: MarkLayer?, isBright: Bool, _ people: PeopleFinder) -> @Sendable (CIImage, CIImage?, Double) -> CIImage {
        { frame, film, time in paint(frame, at: time, layer: layer, film: film, isBright: isBright, sight: Sight(front: { people.mask(of: $0, at: time) }, people: { people.mask(of: $0, at: time) })) }
    }

    /// The film that is written.
    func film(of video: VideoFile) async throws -> Film { try await Film(video, behind: stand?.film, cut: cut, speed: (remix?.speed ?? 100) / 100) }
}
