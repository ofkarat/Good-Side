// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import ImageIO
import UniformTypeIdentifiers

/// Core Image works on the graphics processor. One place for everything that is done with it.
enum Picture {
    /// Colors are mixed as Core Graphics mixes them on a page, so that a mark is equally strong on a photo, in a video and in a PDF.
    static let context = CIContext(options: [.cacheIntermediates: false, .name: "Good Side", .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!])
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Not larger than this side.
    static func reduced(_ picture: CIImage, to side: CGFloat) -> CIImage {
        let share = side / max(picture.extent.width, picture.extent.height, 1)
        guard share < 1 else { return picture }
        return picture.transformed(by: CGAffineTransform(translationX: -picture.extent.minX, y: -picture.extent.minY))
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: share, kCIInputAspectRatioKey: 1])
    }

    static func drawn(_ picture: CIImage) -> CGImage? {
        context.createCGImage(picture, from: picture.extent.integral, format: .RGBA8, colorSpace: sRGB)
    }

    /// A small picture of one place. A mere cutting would keep the whole picture in the memory.
    static func piece(_ place: CGRect, of image: CGImage, side: CGFloat) -> CGImage? {
        guard let part = image.cropping(to: place) else { return nil }
        let share = min(1, side / CGFloat(max(part.width, part.height))), width = max(1, Int(CGFloat(part.width) * share)), height = max(1, Int(CGFloat(part.height) * share))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// How light it is as a whole, from 0 to 1.
    static func light(_ image: CGImage) -> Double {
        let side = 16
        var bytes = [UInt8](repeating: 255, count: side * side)
        bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return Double(bytes.reduce(0) { $0 + Int($1) }) / Double(bytes.count * 255)
    }

    /// On pictures lighter than this the mark is dark.
    static func needsDarkMark(_ light: Double) -> Bool { light > 0.58 }
}

/// A photo: read, covered, marked and written in the format it had.
struct PhotoFile {
    private let source: CGImageSource
    let type: UTType?
    /// More than one: the picture moves, or it has pages.
    let frames: Int
    /// Upright, in pixels.
    let size: CGSize

    init(_ url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { throw WorkFailure.unreadable }
        self.source = source
        type = CGImageSourceGetType(source).flatMap { UTType($0 as String) }
        // A HEIC file may keep other shots of the same moment: only the chosen one counts.
        frames = Self.holdsFrames(type) ? CGImageSourceGetCount(source) : 1
        guard let first = Self.frame(source, frames > 1 ? 0 : CGImageSourceGetPrimaryImageIndex(source)) else { throw WorkFailure.unreadable }
        size = first.picture.extent.size
    }

    private static func holdsFrames(_ type: UTType?) -> Bool { type == .gif || type == .png || type == .tiff }

    private struct Frame {
        /// Upright, from the point zero.
        let picture: CIImage
        let space: CGColorSpace
        let isDeep, isClear: Bool
    }

    private static func frame(_ source: CGImageSource, _ index: Int) -> Frame? {
        guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
        let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any], turn = (info?[kCGImagePropertyOrientation] as? NSNumber)?.int32Value ?? 1
        let upright = CIImage(cgImage: image).oriented(forExifOrientation: turn)
        let picture = upright.transformed(by: CGAffineTransform(translationX: -upright.extent.minX, y: -upright.extent.minY))
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? Picture.sRGB
        return Frame(picture: picture, space: space, isDeep: image.bitsPerComponent > 8, isClear: ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo))
    }

    /// The picture as it is, or its first frame.
    var picture: CIImage? { picture(of: 0) }

    func picture(of number: Int) -> CIImage? { Self.frame(source, index(number))?.picture }

    /// Its frames are pages, each with a picture of its own.
    var hasPages: Bool { type == .tiff }

    private func index(_ number: Int) -> Int { frames > 1 ? number : CGImageSourceGetPrimaryImageIndex(source) }

    // MARK: Saving

    private static let writable = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])

    /// The format of the copy. What macOS cannot write becomes a JPEG, or a PNG when parts of it are clear.
    func target(_ recipe: Recipe) -> UTType {
        // Nothing behind somebody can be kept only by a format that knows clear places.
        if let stand = recipe.stand, stand.backdrop.kind == .clear { return .png }
        switch recipe.options.photoFormat {
        case .jpeg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .same:
            if let type, Self.writable.contains(type.identifier) { return type }
            return Self.frame(source, 0)?.isClear ?? false ? .png : .jpeg
        }
    }

    /// How many frames the copy will have.
    func frames(in type: UTType) -> Int { Self.holdsFrames(type) ? frames : 1 }

    /// The answer: whether anybody or anything stands in front of the background. Nobody asks for it when the background stays as it is.
    @discardableResult func save(to url: URL, as type: UTType, _ recipe: Recipe, progress: (Double) -> Void) throws -> Bool {
        let count = frames(in: type)
        guard let target = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, count, nil) else { throw WorkFailure.unwritable }
        if count > 1, let whole = CGImageSourceCopyProperties(source, nil) { CGImageDestinationSetProperties(target, whole) }
        let people = PeopleFinder(isExact: true)
        var layer: MarkLayer?, hasFront = false
        func front(_ picture: CIImage) -> CIImage? {
            let mask = Ground.mask(of: picture)
            if mask != nil { hasFront = true }
            return mask
        }
        for number in 0..<count {
            try Task.checkCancellation()
            try autoreleasepool {
                let index = index(number)
                guard let frame = Self.frame(source, index) else { throw WorkFailure.unreadable }
                let time = Double(number) * Searcher.step
                if layer == nil { layer = recipe.layer(for: frame.picture.extent.size, isVideo: false) }
                var picture = recipe.paint(frame.picture, at: time, layer: layer, sight: Recipe.Sight(front: front, people: { people.mask(of: $0, at: time) }))
                // A JPEG has no clear places: they become white.
                if type == .jpeg, frame.isClear || recipe.stand?.backdrop.kind == .clear { picture = picture.composited(over: CIImage(color: .white).cropped(to: picture.extent)) }
                let isDeep = frame.isDeep && type != .jpeg && type != .gif
                guard let image = Picture.context.createCGImage(picture, from: CGRect(origin: .zero, size: recipe.size(of: frame.picture.extent.size)), format: isDeep ? .RGBA16 : .RGBA8, colorSpace: frame.space) else { throw WorkFailure.unwritable }
                CGImageDestinationAddImage(target, image, info(index, recipe.options) as CFDictionary)
            }
            progress(Double(number + 1) / Double(count))
        }
        guard CGImageDestinationFinalize(target) else { throw WorkFailure.unwritable }
        return hasFront
    }

    /// What is written down about the picture. The small preview inside the file is never taken over: it would show what is covered.
    private func info(_ index: Int, _ options: SavingOptions) -> [CFString: Any] {
        let old = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        var info: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: options.photoQuality / 100]
        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight, kCGImagePropertyGIFDictionary, kCGImagePropertyPNGDictionary] { info[key] = old[key] }
        if !options.removesInfo {
            for key in [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary, kCGImagePropertyTIFFDictionary] { info[key] = old[key] }
            // The copy is upright already.
            if var tiff = info[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                tiff[kCGImagePropertyTIFFOrientation] = 1
                info[kCGImagePropertyTIFFDictionary] = tiff
            }
        } else if var png = info[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
            // The time of a frame stays, words about the picture do not.
            png = png.filter { [kCGImagePropertyAPNGDelayTime, kCGImagePropertyAPNGUnclampedDelayTime].contains($0.key) }
            info[kCGImagePropertyPNGDictionary] = png
        }
        return info
    }
}
