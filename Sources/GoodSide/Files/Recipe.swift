// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage

/// The kinds of work, in the order of the pages about them.
enum Deed: String, Codable, CaseIterable, Sendable {
    case blur, ground, remix, gif, mark

    /// What can be done with a file of this kind.
    func suits(_ kind: FileKind) -> Bool {
        switch self {
        case .blur: return kind.canBeCovered
        case .ground, .remix: return kind == .photo || kind == .video
        case .gif: return kind == .video
        case .mark: return true
        }
    }
}

/// Everything that has to be done with a file. The preview and the copy are painted from the same one: what was seen is what is saved.
struct Recipe: Sendable {
    /// Nil: the background stays.
    var stand: Stand?
    var veil = Veil()
    /// Nil: neither the shape nor the colors change.
    var remix: Remix?
    /// Nil: no watermark.
    var painter: MarkPainter?
    /// Nil: a video stays a video.
    var gif: GIFPlan?
    /// Nil: all of the video.
    var cut: Cut?
    var options = SavingOptions()

    /// There is nothing to do. A new version is one even when nothing else changes in it: what was written down about the old one is gone.
    var isEmpty: Bool { stand == nil && isOnlyGround }
    /// Nothing but the background is changed.
    var isOnlyGround: Bool { veil.isEmpty && remix == nil && painter == nil && gif == nil }

    var framing: Framing { remix?.framing ?? Framing() }

    /// The file as it was, only in the frame of its copy.
    var original: Recipe {
        guard !framing.isUsual else { return Recipe() }
        var plain = Recipe(), remix = Remix()
        remix.framing = framing
        plain.remix = remix
        return plain
    }

    /// Somebody has to be told from the background before the picture can be painted. This takes a moment.
    var needsSight: Bool { stand != nil || (!veil.isEmpty && veil.parts.contains(.torso)) }

    /// The size of the copy.
    func size(of size: CGSize) -> CGSize { framing.size(of: size) }

    /// The watermark is drawn once for all frames.
    func layer(for size: CGSize, isVideo: Bool) -> MarkLayer? { painter.flatMap { MarkLayer($0, size: self.size(of: size), isVideo: isVideo) } }

    /// Tells who is in a picture. It is asked only when something depends on it.
    struct Sight {
        /// Whatever stands in front. Nil: nothing does.
        let front: (CIImage) -> CIImage?
        /// The people.
        let people: (CIImage) -> CIImage
    }

    /// In this order: what is behind, what is covered, the look, the shape, and on top of everything the watermark. "film": the frame of the
    /// user's own video that plays behind somebody. "isBright": the picture has more light than white.
    func paint(_ picture: CIImage, at time: Double, layer: MarkLayer?, film: CIImage? = nil, isBright: Bool = false, sight: Sight) -> CIImage {
        var new = picture
        if let stand, !stand.isMissing { new = GroundPainter.paint(stand, at: time, on: new, mask: sight.front(picture), film: film) }
        // The outline of a body is looked for in the picture as it was.
        new = CoverPainter.paint(veil, at: time, on: new) { sight.people(picture) }
        if let remix {
            new = RemixPainter.paint(remix, at: time, on: new, isBright: isBright)
            new = remix.framing.apply(to: new)
        }
        return layer?.lay(over: new, at: time) ?? new
    }
}
