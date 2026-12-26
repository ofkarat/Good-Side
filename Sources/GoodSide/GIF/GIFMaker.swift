// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage

/// Makes a GIF of a video, with everything else that is done with it.
struct GIFMaker: Sendable {
    let video: VideoFile
    let recipe: Recipe
    let plan: GIFPlan

    func save(to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        var less = 1.0, data = Data()
        // Too large: smaller pictures, until it fits.
        for round in 0..<5 {
            let (pictures, size, waits) = try await pictures(less) { progress((round == 0 ? 0 : 0.6) + $0 * (round == 0 ? 0.75 : 0.2)) }
            data = try await Library.work {
                GIFWriter(width: Int(size.width), height: Int(size.height)).write(plan.order(pictures.count).map { pictures[$0] }, waits: plan.order(pictures.count).map { waits[$0] }) { progress(0.8 + $0 * 0.2) }
            }
            try Task.checkCancellation()
            let most = plan.most * 1_000_000
            guard most > 0, data.count > most else { break }
            less *= max(0.45, min(0.94, (Double(most) / Double(data.count)).squareRoot() * 0.96))
        }
        do { try data.write(to: url) } catch { throw WorkFailure.unwritable }
    }

    /// The part of the video that is shown. What is longer than any GIF ends where it has to.
    private var cut: Cut {
        let cut = recipe.cut ?? Cut(start: 0, end: video.length)
        return Cut(start: cut.start, end: min(cut.end, cut.start + GIFPlan.longest))
    }

    /// Handed over to the queue it is read on, and used only there.
    private struct Source: @unchecked Sendable {
        let reader: AVAssetReader, output: AVAssetReaderOutput
    }

    /// The pictures from the first to the last, three bytes for a point, and how long each of them stays.
    private func pictures(_ less: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> ([GIFWriter.Picture], CGSize, [Int]) {
        let film = try await Film(video, behind: recipe.stand?.film, cut: cut, speed: plan.speed / 100 * (recipe.remix?.speed ?? 100) / 100)
        var recipe = recipe
        let size = plan.size(of: recipe.size(of: video.size), less: less)
        // The frames are made small before they are painted, so nothing else has to make them smaller.
        recipe.remix?.framing.side = 0
        let share = min(1, size.width / recipe.size(of: video.size).width)
        let own = CGSize(width: max(2, (video.size.width * share).rounded()), height: max(2, (video.size.height * share).rounded()))
        let layer = recipe.layer(for: own, isVideo: true)
        let reader = try AVAssetReader(asset: film.asset), output = AVAssetReaderVideoCompositionOutput(videoTracks: film.pictures, videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.videoComposition = film.composition(size, share: share, rate: Double(plan.rate), isPlain: true, recipe.painting(layer, isBright: false, PeopleFinder(isExact: true)))
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw WorkFailure.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? WorkFailure.unreadable }
        let source = Source(reader: reader, output: output)
        return try await Library.work {
            let (reader, output) = (source.reader, source.output)
            var pictures: [GIFWriter.Picture] = [], times: [Double] = []
            while reader.status == .reading {
                if Task.isCancelled {
                    reader.cancelReading()
                    throw CancellationError()
                }
                try autoreleasepool {
                    guard let sample = output.copyNextSampleBuffer(), let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
                    pictures.append(try Self.bytes(buffer, size))
                    times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
                    progress(min(1, (times.last ?? 0) / max(film.length, 0.01)))
                }
            }
            if reader.status == .failed { throw reader.error ?? WorkFailure.unreadable }
            guard !pictures.isEmpty else { throw WorkFailure.unreadable }
            return (pictures, size, Self.waits(times, to: film.length))
        }
    }

    /// Whole hundredths of a second that never run away from the video.
    static func waits(_ times: [Double], to end: Double) -> [Int] {
        guard let first = times.first else { return [] }
        let marks = times.map { Int((($0 - first) * 100).rounded()) } + [Int((max(end, (times.last ?? 0) - first + 0.02) * 100).rounded())]
        return times.indices.map { max(2, marks[$0 + 1] - marks[$0]) }
    }

    private static func bytes(_ buffer: CVPixelBuffer, _ size: CGSize) throws -> GIFWriter.Picture {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = Int(size.width), height = Int(size.height), line = CVPixelBufferGetBytesPerRow(buffer)
        guard let start = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetWidth(buffer) >= width, CVPixelBufferGetHeight(buffer) >= height else { throw WorkFailure.unreadable }
        return GIFWriter.Picture(unsafeUninitializedCapacity: width * height * 3) { target, count in
            for y in 0..<height {
                let row = start + y * line, goal = y * width * 3
                for x in 0..<width {
                    target[goal + x * 3] = row[x * 4 + 2]
                    target[goal + x * 3 + 1] = row[x * 4 + 1]
                    target[goal + x * 3 + 2] = row[x * 4]
                }
            }
            count = width * height * 3
        }
    }
}
