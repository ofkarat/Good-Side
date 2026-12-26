// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage
import UniformTypeIdentifiers
import VideoToolbox

/// A video: what macOS knows about it, its frames for the search, and the finished copy.
struct VideoFile: @unchecked Sendable {
    let asset: AVURLAsset
    let track: AVAssetTrack
    /// Upright, in pixels.
    let size: CGSize
    /// In seconds.
    let length: Double
    let rate: Double
    /// Bits in a second.
    let bits: Double
    let turn: CGImagePropertyOrientation
    private let format: CMFormatDescription?
    /// Into how many parts it divides a second: in the copy every frame has exactly the time it had.
    private let scale: CMTimeScale

    init(_ url: URL) async throws {
        asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, try await track.load(.isDecodable) else { throw WorkFailure.unreadable }
        let (own, way, rate, bits, formats, scale) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate, .formatDescriptions, .naturalTimeScale)
        let upright = CGRect(origin: .zero, size: own).applying(way).standardized.size
        guard upright.width > 0, upright.height > 0 else { throw WorkFailure.unreadable }
        self.track = track
        size = upright
        length = try await asset.load(.duration).seconds
        self.rate = rate > 0 ? Double(rate) : 30
        self.bits = Double(bits)
        self.scale = scale
        format = formats.first
        turn = Self.turn(way)
    }

    /// How the frames have to be turned to stand upright.
    static func turn(_ way: CGAffineTransform) -> CGImagePropertyOrientation {
        let isMirrored = way.a * way.d - way.b * way.c < 0
        if abs(way.b) > abs(way.a) { return way.b > 0 ? isMirrored ? .leftMirrored : .right : isMirrored ? .rightMirrored : .left }
        return way.a < 0 ? isMirrored ? .upMirrored : .down : isMirrored ? .downMirrored : .up
    }

    // MARK: Colors

    private func color(_ key: CFString) -> String? {
        format.flatMap { CMFormatDescriptionGetExtension($0, extensionKey: key) } as? String
    }

    /// Brighter than usual: more colors have to be kept.
    var isHDR: Bool {
        let light = color(kCMFormatDescriptionExtension_TransferFunction)
        return light == kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String || light == kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String
    }

    /// Those every display and every GIF knows.
    static let plainColors = (primaries: AVVideoColorPrimaries_ITU_R_709_2, light: AVVideoTransferFunction_ITU_R_709_2, matrix: AVVideoYCbCrMatrix_ITU_R_709_2)

    var colors: (primaries: String, light: String, matrix: String) {
        if isHDR { return (AVVideoColorPrimaries_ITU_R_2020, color(kCMFormatDescriptionExtension_TransferFunction) ?? AVVideoTransferFunction_ITU_R_2100_HLG, AVVideoYCbCrMatrix_ITU_R_2020) }
        let isWide = color(kCMFormatDescriptionExtension_ColorPrimaries) == kCMFormatDescriptionColorPrimaries_P3_D65 as String
        return (isWide ? AVVideoColorPrimaries_P3_D65 : AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrix_ITU_R_709_2)
    }

    // MARK: Pictures

    func picture(at time: Double, side: CGFloat) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: side, height: side)
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 2)
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 2)
        return try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
    }

    /// The frames between two moments, one after another and not larger than "side", as they lie in the file: not upright yet.
    /// "look" says whether to go on.
    func frames(from start: Double, to end: Double, side: Double, _ look: (CVPixelBuffer, Double) throws -> Bool) throws {
        guard end > start else { return }
        let reader = try AVAssetReader(asset: asset), isTurned = [.left, .right, .leftMirrored, .rightMirrored].contains(turn)
        let own = isTurned ? CGSize(width: size.height, height: size.width) : size, share = min(1, side / Double(max(own.width, own.height)))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: max(2, Int((own.width * share / 2).rounded()) * 2),
            kCVPixelBufferHeightKey as String: max(2, Int((own.height * share / 2).rounded()) * 2),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        output.alwaysCopiesSampleData = false
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, start), preferredTimescale: 60_000), end: CMTime(seconds: end, preferredTimescale: 60_000))
        guard reader.canAdd(output) else { throw WorkFailure.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? WorkFailure.unreadable }
        defer { if reader.status == .reading { reader.cancelReading() } }
        var goesOn = true
        while goesOn {
            try Task.checkCancellation()
            goesOn = try autoreleasepool {
                guard let sample = output.copyNextSampleBuffer() else { return false }
                guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return true }
                return try look(buffer, CMSampleBufferGetPresentationTimeStamp(sample).seconds)
            }
        }
        if reader.status == .failed { throw reader.error ?? WorkFailure.unreadable }
    }

    /// One frame, painted like all the others, as a photo. "wish": what has to be looked for in it first. "place": where a file with this ending goes.
    func saveFrame(at time: Double, _ recipe: Recipe, _ wish: Searcher.Wish?, to place: @Sendable (String) -> URL) async throws -> URL {
        let moment = CMTime(seconds: time, preferredTimescale: 60_000)
        func frame(_ asset: AVAsset, _ composition: AVVideoComposition?) async throws -> CGImage {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.videoComposition = composition
            (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (.zero, .zero)
            return try await generator.image(at: moment).image
        }
        var recipe = recipe
        if let wish {
            let plain = try await frame(asset, nil), seen = try await Library.work { try Searcher(wish: wish).look(at: CIImage(cgImage: plain), time: time) }
            // The frame that is painted may be a hair earlier than it was asked for.
            recipe.veil.tracks = TrackBuilder(length: nil).tracks([seen]).map { track in
                var track = track
                (track.start, track.end) = (0, length + 1)
                return track
            }
            recipe.veil.spared = []
        }
        let film = try await Film(self, behind: recipe.stand?.film), painting = recipe.painting(recipe.layer(for: size, isVideo: true), isBright: false, PeopleFinder(isExact: true))
        let painted = try await frame(film.asset, film.composition(recipe.size(of: size), isPlain: true, painting)), data = NSMutableData()
        let type: UTType = recipe.options.photoFormat == .heic ? .heic : recipe.options.photoFormat == .png ? .png : .jpeg
        guard let image = Picture.drawn(CIImage(cgImage: painted)), let target = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { throw WorkFailure.unwritable }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: recipe.options.photoQuality / 100] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { throw WorkFailure.unwritable }
        let url = place(type == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "png")
        do { try data.write(to: url, options: .atomic) } catch { throw WorkFailure.unwritable }
        return url
    }

    // MARK: Saving

    /// A container that takes everything this one has. Old kinds become MP4.
    static func target(_ url: URL) -> (type: AVFileType, ending: String) {
        switch url.pathExtension.lowercased() {
        case "mov", "qt": return (.mov, "mov")
        case "m4v": return (.m4v, "m4v")
        default: return (.mp4, "mp4")
        }
    }

    /// Writes the copy. The sound goes over as it is, without being pressed a second time, unless a piece of it is missing or it goes faster.
    func save(to url: URL, as type: AVFileType, _ recipe: Recipe, progress: @escaping (Double) -> Void) async throws {
        let film = try await recipe.film(of: self), target = recipe.size(of: size), layer = recipe.layer(for: size, isVideo: true)
        let reader = try AVAssetReader(asset: film.asset), writer = try AVAssetWriter(outputURL: url, fileType: type)
        writer.shouldOptimizeForNetworkUse = true
        if !recipe.options.removesInfo { writer.metadata = (try? await asset.load(.metadata)) ?? [] }

        let frames = AVAssetReaderVideoCompositionOutput(videoTracks: film.pictures, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: isHDR ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        frames.videoComposition = film.composition(target, recipe.painting(layer, isBright: isHDR, PeopleFinder(isExact: true)))
        frames.alwaysCopiesSampleData = false
        let pictures = AVAssetWriterInput(mediaType: .video, outputSettings: settings(recipe.options, target))
        pictures.expectsMediaDataInRealTime = false
        pictures.mediaTimeScale = film.isWhole ? scale : 60_000
        guard reader.canAdd(frames), writer.canAdd(pictures) else { throw WorkFailure.unwritable }
        reader.add(frames)
        writer.add(pictures)

        var pairs: [(AVAssetReaderOutput, AVAssetWriterInput)] = [(frames, pictures)]
        for sound in recipe.remix?.isSilent == true ? [] : film.sounds {
            guard let pair = try await self.sound(sound, reader, writer, isWhole: film.isWhole) else { continue }
            pairs.append(pair)
        }

        guard writer.startWriting() else { throw writer.error ?? WorkFailure.unwritable }
        guard reader.startReading() else { throw reader.error ?? WorkFailure.unreadable }
        writer.startSession(atSourceTime: .zero)
        let length = max(film.length, 0.01), carrier = Carrier(pairs, writer)
        await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                DispatchQueue(label: "com.ofkarat.goodside.video", qos: .userInitiated).async {
                    carrier.run { progress(min(1, $0 / length)) }
                    done.resume()
                }
            }
        } onCancel: { carrier.stop() }
        guard !carrier.isStopped else {
            reader.cancelReading()
            writer.cancelWriting()
            throw CancellationError()
        }
        guard reader.status != .failed, writer.status == .writing else {
            let reason = reader.error ?? writer.error
            reader.cancelReading()
            writer.cancelWriting()
            throw reason ?? WorkFailure.unwritable
        }
        // A sound that was cut or goes faster may ring on for a moment: the copy ends with its last picture.
        if !film.isWhole { writer.endSession(atSourceTime: CMTime(seconds: film.length, preferredTimescale: 60_000)) }
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? WorkFailure.unwritable }
    }

    /// Carries the frames (the first pair) and the sounds over, each as fast as the writer takes it. It works on a queue of its own
    /// and can be stopped from anywhere.
    private final class Carrier: @unchecked Sendable {
        private let pairs: [(AVAssetReaderOutput, AVAssetWriterInput)]
        private let writer: AVAssetWriter
        private let lock = NSLock()
        private var wasStopped = false

        init(_ pairs: [(AVAssetReaderOutput, AVAssetWriterInput)], _ writer: AVAssetWriter) {
            self.pairs = pairs
            self.writer = writer
        }

        var isStopped: Bool { lock.withLock { wasStopped } }
        func stop() { lock.withLock { wasStopped = true } }

        func run(_ report: (Double) -> Void) {
            var open = Array(pairs.indices)
            while !open.isEmpty, writer.status == .writing, !isStopped {
                var waits = true
                for number in open where pairs[number].1.isReadyForMoreMediaData {
                    waits = false
                    autoreleasepool {
                        let (output, input) = pairs[number]
                        if let sample = output.copyNextSampleBuffer(), input.append(sample) {
                            if number == 0 { report(CMSampleBufferGetPresentationTimeStamp(sample).seconds) }
                        } else {
                            input.markAsFinished()
                            open.removeAll { $0 == number }
                        }
                    }
                }
                if waits { usleep(2000) }
            }
        }
    }

    /// The sound as it is; only when the container does not take it, it is written anew.
    private func sound(_ track: AVAssetTrack, _ reader: AVAssetReader, _ writer: AVAssetWriter, isWhole: Bool) async throws -> (AVAssetReaderOutput, AVAssetWriterInput)? {
        let format = try await track.load(.formatDescriptions).first
        let kind = format.map { CMFormatDescriptionGetMediaSubType($0) }
        if isWhole, writer.outputFileType == .mov || kind == kAudioFormatMPEG4AAC {
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil), input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: format)
            output.alwaysCopiesSampleData = false
            if reader.canAdd(output), writer.canAdd(input) {
                reader.add(output)
                writer.add(input)
                return (output, input)
            }
        }
        let shape = format.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }, channels = min(2, max(1, Int(shape?.mChannelsPerFrame ?? 2)))
        let speed = min(48_000, max(8_000, shape?.mSampleRate ?? 44_100))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: channels, AVSampleRateKey: speed])
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: channels, AVSampleRateKey: speed, AVEncoderBitRateKey: 96_000 * channels])
        // Faster or slower, a voice stays as high as it is.
        output.audioTimePitchAlgorithm = .spectral
        guard reader.canAdd(output), writer.canAdd(input) else { return nil }
        reader.add(output)
        writer.add(input)
        return (output, input)
    }

    /// The same quality needs a little more room than before: the picture is pressed a second time. A video that was pressed hard
    /// already gets more of it, but does not become many times larger.
    private func settings(_ options: SavingOptions, _ size: CGSize) -> [String: Any] {
        let isNew = isHDR || max(size.width, size.height) > 4096 || format.map { CMFormatDescriptionGetMediaSubType($0) } == kCMVideoCodecType_HEVC
        let points = Double(size.width * size.height) * min(rate, 60), least = points * (isNew ? 0.05 : 0.08), most = points * (isNew ? 0.16 : 0.24)
        let bits = bits * Double(size.width * size.height / (self.size.width * self.size.height)), usual = min(max(bits * 1.15, bits > 0 ? min(least, bits * 2.5) : least), most), colors = colors
        var pressing: [String: Any] = [
            AVVideoAverageBitRateKey: Int(options.savesSpace ? usual * 0.5 : usual),
            AVVideoExpectedSourceFrameRateKey: Int(rate.rounded()),
            AVVideoMaxKeyFrameIntervalDurationKey: 2,
        ]
        pressing[AVVideoProfileLevelKey] = isHDR ? kVTProfileLevel_HEVC_Main10_AutoLevel as String : isNew ? kVTProfileLevel_HEVC_Main_AutoLevel as String : AVVideoProfileLevelH264HighAutoLevel
        return [
            AVVideoCodecKey: isNew ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width / 2) * 2, AVVideoHeightKey: Int(size.height / 2) * 2,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: colors.primaries, AVVideoTransferFunctionKey: colors.light, AVVideoYCbCrMatrixKey: colors.matrix],
            AVVideoCompressionPropertiesKey: pressing,
        ]
    }
}
