// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import SwiftUI

/// Paints a photo or a page of one file with everything that is done with it. While one picture is being painted only the newest wish waits.
@MainActor
final class PreviewMaker: ObservableObject {
    @Published private(set) var image: CGImage?
    /// Whether anything stands in front of the background. Nil: nobody has asked yet.
    @Published private(set) var hasFront: Bool?

    enum Source {
        case picture(FileItem)
        case page(PDFFile, Int)
    }

    struct Wish {
        let source: Source
        var recipe: Recipe
        let time: Double
        /// The longer side in pixels of the display.
        let side: CGFloat
    }

    private var next: Wish?
    private var isBusy = false
    /// The picture that is shown now: it is needed anew with every move of a slider.
    private var plain: CGImage?
    private let sights = Sights()

    /// Who is in the last picture: finding it takes longer than everything else, and moving a slider does not change it.
    private final class Sights: @unchecked Sendable {
        private let lock = NSLock(), people = PeopleFinder(isExact: true)
        private var known: (name: String, mask: CIImage?)?

        var hasFront: Bool? { lock.withLock { known.map { $0.mask != nil } } }

        func sight(_ name: String, _ time: Double) -> Recipe.Sight {
            Recipe.Sight(front: { [self] picture in
                if let known = lock.withLock({ known }), known.name == name { return known.mask }
                let mask = Ground.mask(of: picture)
                lock.withLock { known = (name, mask) }
                return mask
            }, people: { [people] in people.mask(of: $0, at: time) })
        }
    }

    func show(_ wish: Wish) {
        next = wish
        guard !isBusy else { return }
        isBusy = true
        Task {
            while let wish = next {
                next = nil
                if plain == nil, case .picture(let file) = wish.source { plain = await file.picture() }
                // Until somebody is found the picture is shown as it is.
                if image == nil, wish.recipe.needsSight {
                    var quick = wish
                    quick.recipe = wish.recipe.original
                    image = try? await Library.work { [sights, plain, quick] in Self.paint(quick, plain, sights) }
                }
                if let new = try? await Library.work({ [sights, plain] in Self.paint(wish, plain, sights) }) { image = new }
                if hasFront != sights.hasFront { hasFront = sights.hasFront }
            }
            isBusy = false
        }
    }

    private nonisolated static func paint(_ wish: Wish, _ picture: CGImage?, _ sights: Sights) -> CGImage? {
        let plain: CIImage
        switch wish.source {
        case .picture:
            guard let picture else { return nil }
            // What is left of it has to fill the display, so all of it may have to be larger.
            let whole = CIImage(cgImage: picture), copy = wish.recipe.size(of: whole.extent.size), share = min(1, wish.side / max(copy.width, copy.height, 1))
            plain = Picture.reduced(whole, to: max(whole.extent.width, whole.extent.height) * share)
        case .page(let file, let number):
            let size = file.size(of: number)
            guard let page = file.picture(of: number, scale: wish.side / max(size.width, size.height, 1)) else { return nil }
            plain = CIImage(cgImage: page)
        }
        // Whole pixels, or the edges of the picture would be half clear.
        let frame = CGRect(x: 0, y: 0, width: plain.extent.width.rounded(.down), height: plain.extent.height.rounded(.down))
        let painted = wish.recipe.paint(plain.cropped(to: frame), at: wish.time, layer: wish.recipe.layer(for: frame.size, isVideo: false), sight: sights.sight("\(wish.time) \(frame.width)", wish.time))
        return Picture.drawn(painted.cropped(to: CGRect(origin: .zero, size: wish.recipe.size(of: frame.size))))
    }
}
