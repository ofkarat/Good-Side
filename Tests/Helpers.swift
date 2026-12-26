// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A clock the tests turn by hand.
final class FakeClock {
    var now = Date(timeIntervalSinceReferenceDate: 820_000_000)
    func run(_ seconds: TimeInterval) { now += seconds }
}

/// Waits until something becomes true. The patience is for a Mac that is busy with other things: usually it takes a moment.
@MainActor func until(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<12_000 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return condition()
}

// MARK: Pictures

/// Draws a picture; places are counted from the lower left corner.
func drawn(_ width: Int, _ height: Int, isClear: Bool = false, _ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: (isClear ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)!
    draw(context)
    return context.makeImage()!
}

/// The colors of single points, from 0 to 255, counted from the upper left corner.
struct Points {
    private let bytes: [UInt8]
    let width, height: Int

    init(_ image: CGImage) {
        (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        self.bytes = bytes
    }

    init(_ url: URL, frame: Int = 0) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, frame, nil) else { throw WorkFailure.unreadable }
        self.init(image)
    }

    /// Shares of the width and the height.
    subscript(_ x: Double, _ y: Double) -> [Int] {
        let place = (min(height - 1, Int(y * Double(height))) * width + min(width - 1, Int(x * Double(width)))) * 4
        return (0..<4).map { Int(bytes[place + $0]) }
    }

    /// How much the points of a part differ among themselves.
    func roughness(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Double {
        var values: [Double] = []
        for down in Int(y.lowerBound * Double(height))..<Int(y.upperBound * Double(height)) { for across in Int(x.lowerBound * Double(width))..<Int(x.upperBound * Double(width)) { values.append(Double(bytes[(down * width + across) * 4])) } }
        let middle = values.reduce(0, +) / Double(values.count)
        return (values.reduce(0) { $0 + ($1 - middle) * ($1 - middle) } / Double(values.count)).squareRoot()
    }
}

func isLike(_ color: [Int], _ red: Int, _ green: Int, _ blue: Int, _ far: Int = 14) -> Bool { abs(color[0] - red) <= far && abs(color[1] - green) <= far && abs(color[2] - blue) <= far }

func write(_ images: [CGImage], _ name: String, _ type: UTType, _ info: [CFString: Any] = [:], whole: [CFString: Any]? = nil) throws -> URL {
    let url = testRoot.appendingPathComponent(name)
    guard let target = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil) else { throw WorkFailure.unwritable }
    if let whole { CGImageDestinationSetProperties(target, whole as CFDictionary) }
    for image in images { CGImageDestinationAddImage(target, image, info as CFDictionary) }
    guard CGImageDestinationFinalize(target) else { throw WorkFailure.unwritable }
    return url
}

func info(_ url: URL, _ frame: Int = 0) -> [CFString: Any] {
    CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, frame, nil) as? [CFString: Any] } ?? [:]
}

/// Black and white squares: any blur is seen at once.
func chessboard(_ width: Int, _ height: Int, side: Int = 8) -> CGImage {
    drawn(width, height) { context in
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        for y in 0..<height / side + 1 { for x in 0..<width / side + 1 where (x + y) % 2 == 0 { context.fill(CGRect(x: x * side, y: y * side, width: side, height: side)) } }
    }
}

// MARK: A video

/// Two seconds, almost thirty frames each, as television has them: a light square with a pattern goes from the left to the right over a gray wall, and a tone sounds.
/// "count": another number of frames. "color": instead of the wall, one color from edge to edge. "about": what is written down about it.
func film(_ name: String, size: CGSize = CGSize(width: 640, height: 360), turned: Bool = false, count: Int = 60, color: CGColor? = nil, about: [AVMetadataItem] = []) async throws -> URL {
    let url = testRoot.appendingPathComponent(name)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let pictures = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)])
    pictures.mediaTimeScale = 30_000
    writer.metadata = about
    if turned { pictures.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: size.height, ty: 0) }
    let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: pictures, sourcePixelBufferAttributes: nil)
    let sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: 44_100, AVEncoderBitRateKey: 64_000])
    writer.add(pictures)
    writer.add(sound)
    guard writer.startWriting() else { throw writer.error ?? WorkFailure.unwritable }
    writer.startSession(atSourceTime: .zero)
    // Whichever the writer is ready for comes next: it waits for the one that is behind.
    var number = 0, part = 0
    while number < count || part < 4 {
        if number < count, pictures.isReadyForMoreMediaData {
            guard let buffer = wall(size, x: 0.2 + 0.6 * Double(number) / Double(count - 1), color), frames.append(buffer, withPresentationTime: CMTime(value: Int64(number) * 1001, timescale: 30_000)) else { throw writer.error ?? WorkFailure.unwritable }
            number += 1
            if number == count { pictures.markAsFinished() }
        } else if part < 4, sound.isReadyForMoreMediaData {
            guard let sample = tone(from: part * 22_050, count: 22_050), sound.append(sample) else { throw writer.error ?? WorkFailure.unwritable }
            part += 1
            if part == 4 { sound.markAsFinished() }
        } else {
            try await Task.sleep(nanoseconds: 1_000_000)
        }
    }
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? WorkFailure.unwritable }
    return url
}

private func wall(_ size: CGSize, x: Double, _ color: CGColor?) -> CVPixelBuffer? {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, [kCVPixelBufferCGBitmapContextCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &buffer)
    guard let buffer else { return nil }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: Picture.sRGB,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
    context.setFillColor(color ?? CGColor(gray: 0.45, alpha: 1))
    context.fill(CGRect(origin: .zero, size: size))
    if color != nil { return buffer }
    // A wall is never quite even.
    for number in 0..<90 {
        context.setFillColor(CGColor(gray: 0.38 + 0.12 * MarkPlan.chance(number), alpha: 1))
        context.fill(CGRect(x: MarkPlan.chance(number + 200) * size.width, y: MarkPlan.chance(number + 500) * size.height, width: 26, height: 18))
    }
    let side = size.height * 0.26, place = CGRect(x: x * size.width - side / 2, y: size.height / 2 - side / 2, width: side, height: side)
    context.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.2, alpha: 1))
    context.fill(place)
    context.setFillColor(CGColor(srgbRed: 0.1, green: 0.1, blue: 0.5, alpha: 1))
    context.fill(place.insetBy(dx: side * 0.28, dy: side * 0.28))
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: place.minX + side * 0.4, y: place.minY + side * 0.4, width: side * 0.2, height: side * 0.2))
    return buffer
}

/// A part of a tone as the writer takes it.
private func tone(from start: Int, count: Int) -> CMSampleBuffer? {
    var shape = AudioStreamBasicDescription(mSampleRate: 44_100, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
    var format: CMFormatDescription?, block: CMBlockBuffer?, sample: CMSampleBuffer?
    CMAudioFormatDescriptionCreate(allocator: nil, asbd: &shape, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
    let waves = (0..<count).map { Int16(6000 * sin(Double(start + $0) * 440 * 2 * .pi / 44_100)) }, bytes = count * 2
    guard let format, CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: bytes, flags: 0, blockBufferOut: &block) == 0, let block else { return nil }
    _ = waves.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes) }
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count, presentationTimeStamp: CMTime(value: Int64(start), timescale: 44_100), packetDescriptions: nil, sampleBufferOut: &sample)
    return sample
}
