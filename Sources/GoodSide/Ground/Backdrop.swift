// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage

/// What is seen behind somebody instead of what was there. One for all files.
struct Backdrop: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        /// The old background, only out of focus.
        case fog
        /// Nothing at all: a photo becomes a PNG with a clear background.
        case clear
        case color
        /// One of the scenes that come with the app.
        case scene
        /// A photo or a video of the user's own.
        case own
    }

    var kind = Kind.fog
    /// How far the old background is out of focus, in percent.
    var strength = 60.0
    /// As 0xRRGGBB.
    var color: UInt32 = 0xF2B8E6
    var scene = Scene.sunset
    /// Where the user's own picture or video is.
    var path: String?
    /// Where somebody ends, from -100 to 100: more of the edge goes, or more of it stays.
    var edge = 0.0
    /// How softly the edge ends, in percent.
    var softness = 25.0

    var url: URL? { path.map { URL(fileURLWithPath: $0) } }
}

/// The scenes to stand in front of. They are drawn, so they are sharp in every size, and most of them move.
enum Scene: String, Codable, CaseIterable, Sendable { case studio, sunset, night, neon, lights, clouds, rays, hearts }

/// What is known about the background of one file while it is being painted: all of it is ready, and nothing has to be read any more.
struct Stand: @unchecked Sendable, Equatable {
    let backdrop: Backdrop
    /// The user's own picture. Nil: there is none, or it is a video, and its frames come with those of the file.
    var picture: CIImage?
    var film: AVURLAsset?

    /// The picture or the video could not be read.
    var isMissing: Bool { backdrop.kind == .own && picture == nil && film == nil }

    static func == (one: Stand, two: Stand) -> Bool { one.backdrop == two.backdrop && one.picture === two.picture && one.film === two.film }
}

/// The user's own backgrounds, read once.
@MainActor
enum Backdrops {
    private static var known: [String: (picture: CIImage?, film: AVURLAsset?)] = [:]

    static func stand(_ backdrop: Backdrop) -> Stand {
        guard backdrop.kind == .own, let path = backdrop.path else { return Stand(backdrop: backdrop) }
        if known[path] == nil { known[path] = read(URL(fileURLWithPath: path)) }
        return Stand(backdrop: backdrop, picture: known[path]?.picture, film: known[path]?.film)
    }

    /// Not larger than any video: a photo of fifty megapixels behind every frame would only cost time.
    private static func read(_ url: URL) -> (CIImage?, AVURLAsset?) {
        switch FileKind.of(url) {
        case .photo: return ((try? PhotoFile(url))?.picture.flatMap { Picture.drawn(Picture.reduced($0, to: 3840)) }.map { CIImage(cgImage: $0) }, nil)
        case .video: return FileManager.default.isReadableFile(atPath: url.path) ? (nil, AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])) : (nil, nil)
        default: return (nil, nil)
        }
    }

    static func forget() { known = [:] }
}
