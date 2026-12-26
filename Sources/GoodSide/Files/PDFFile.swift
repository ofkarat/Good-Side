// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// A PDF: every page is drawn anew with the mark on it. Text stays text, and links go on working. A page with something covered
/// becomes a picture, so that nothing can be found under the cover.
struct PDFFile: @unchecked Sendable {
    let document: PDFDocument
    var pages: Int { document.pageCount }

    init(_ url: URL) throws {
        guard let document = PDFDocument(url: url) else { throw WorkFailure.unreadable }
        guard !document.isLocked || document.unlock(withPassword: "") else { throw WorkFailure.locked }
        guard document.pageCount > 0 else { throw WorkFailure.unreadable }
        self.document = document
    }

    /// Upright, in points.
    func size(of number: Int) -> CGSize {
        guard let page = document.page(at: number) else { return .zero }
        let box = page.bounds(for: .cropBox).size
        return page.rotation % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
    }

    /// The page as a picture, upright and on white.
    func picture(of number: Int, scale: CGFloat) -> CGImage? {
        guard let page = document.page(at: number) else { return nil }
        let size = size(of: number), width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard width > 0, height > 0, let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.scaleBy(x: CGFloat(width) / size.width, y: CGFloat(height) / size.height)
        Self.draw(page, in: context)
        return context.makeImage()
    }

    /// The page as it is, upright and from the point zero.
    private static func draw(_ page: PDFPage, in context: CGContext) {
        // Filled forms, notes and signatures are not a part of the page itself: PDFKit draws them together with it.
        guard let own = page.pageRef, !page.annotations.contains(where: { $0.type != "Link" && $0.shouldDisplay }) else { return page.draw(with: .cropBox, to: context) }
        context.saveGState()
        context.concatenate(way(page))
        context.clip(to: page.bounds(for: .cropBox))
        context.drawPDFPage(own)
        context.restoreGState()
    }

    /// Looks for faces and other parts on a page.
    func look(at number: Int, with searcher: Searcher) throws -> SeenFrame {
        guard let image = picture(of: number, scale: scale(for: size(of: number))) else { throw WorkFailure.unreadable }
        return try searcher.look(at: CIImage(cgImage: image), time: Double(number))
    }

    /// The share of a page: not finer than the eye sees, and never a gigantic picture.
    private func scale(for size: CGSize) -> CGFloat { min(200 / 72, 4500 / max(size.width, size.height, 1)) }

    // MARK: Saving

    func save(to url: URL, _ recipe: Recipe, progress: (Double) -> Void) throws {
        let words = document.documentAttributes ?? [:]
        var notes: [CFString: Any] = [kCGPDFContextCreator: "Good Side"]
        if let title = words[PDFDocumentAttribute.titleAttribute] as? String { notes[kCGPDFContextTitle] = title }
        if !recipe.options.removesInfo, let author = words[PDFDocumentAttribute.authorAttribute] as? String { notes[kCGPDFContextAuthor] = author }
        guard let context = CGContext(url as CFURL, mediaBox: nil, notes as CFDictionary) else { throw WorkFailure.unwritable }

        var isPlain = [Bool](repeating: true, count: pages)
        for number in 0..<pages {
            try Task.checkCancellation()
            autoreleasepool {
                let size = size(of: number), hasCovers = !recipe.veil.covers(at: Double(number)).isEmpty
                var box = CGRect(origin: .zero, size: size)
                context.beginPage(mediaBox: &box)
                if !hasCovers, !recipe.options.locksPages {
                    if let page = document.page(at: number) { Self.draw(page, in: context) }
                    mark(context, size, recipe.painter)
                } else {
                    isPlain[number] = false
                    if let image = flat(number, size, recipe) { context.draw(image, in: box) }
                    // On a locked page the mark is a part of the picture already.
                    if !recipe.options.locksPages { mark(context, size, recipe.painter) }
                }
                context.endPage()
            }
            progress(Double(number + 1) / Double(pages))
        }
        context.closePDF()
        try returnLinks(to: url, isPlain)
    }

    private func mark(_ context: CGContext, _ size: CGSize, _ painter: MarkPainter?) { painter?.draw(in: context, size: size) }

    /// The page as one picture with everything on it.
    private func flat(_ number: Int, _ size: CGSize, _ recipe: Recipe) -> CGImage? {
        guard let image = picture(of: number, scale: scale(for: size)) else { return nil }
        var picture = CoverPainter.paint(recipe.veil, at: Double(number), on: CIImage(cgImage: image)) { PeopleFinder(isExact: true).mask(of: CIImage(cgImage: image), at: 0) }
        if recipe.options.locksPages, let painter = recipe.painter, let layer = MarkLayer(painter, size: picture.extent.size, isVideo: false) { picture = layer.lay(over: picture, at: 0) }
        guard let drawn = Picture.drawn(picture) else { return nil }
        // As a JPEG inside the PDF, or ten pages would take a hundred megabytes.
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return drawn }
        CGImageDestinationAddImage(target, drawn, [kCGImageDestinationLossyCompressionQuality: recipe.options.savesSpace ? 0.6 : 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(target), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return drawn }
        return CGImageSourceCreateImageAtIndex(source, 0, nil) ?? drawn
    }

    /// Links and the table of contents are not drawn, so they are put back afterwards.
    private func returnLinks(to url: URL, _ isPlain: [Bool]) throws {
        var links: [(page: Int, link: PDFAnnotation)] = []
        for number in 0..<pages where isPlain[number] {
            for link in document.page(at: number)?.annotations ?? [] where link.type == "Link" { links.append((number, link)) }
        }
        guard !links.isEmpty || document.outlineRoot != nil, let copy = PDFDocument(data: try Data(contentsOf: url)) else { return }
        for (number, link) in links {
            guard let old = document.page(at: number), let page = copy.page(at: number) else { continue }
            let new = PDFAnnotation(bounds: link.bounds.applying(Self.way(old)), forType: .link, withProperties: nil)
            if let goal = link.action as? PDFActionURL, let address = goal.url {
                new.action = PDFActionURL(url: address)
            } else if let goal = link.destination ?? (link.action as? PDFActionGoTo)?.destination, let target = destination(goal, in: copy) {
                new.action = PDFActionGoTo(destination: target)
            } else {
                continue
            }
            page.addAnnotation(new)
        }
        if let root = document.outlineRoot { copy.outlineRoot = outline(root, in: copy) }
        guard copy.write(to: url) else { throw WorkFailure.unwritable }
    }

    /// From a place on the old page to the same place on the new one, which begins at zero and stands upright.
    static func way(_ page: PDFPage) -> CGAffineTransform {
        let box = page.bounds(for: .cropBox), start = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        switch (page.rotation % 360 + 360) % 360 {
        case 90: return start.concatenating(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: box.width))
        case 180: return start.concatenating(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: box.width, ty: box.height))
        case 270: return start.concatenating(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: box.height, ty: 0))
        default: return start
        }
    }

    private func destination(_ goal: PDFDestination, in copy: PDFDocument) -> PDFDestination? {
        guard let old = goal.page, let page = copy.page(at: document.index(for: old)) else { return nil }
        var point = goal.point
        // "Not said" is written down as a gigantic number.
        if abs(point.x) > 1_000_000 { point.x = old.bounds(for: .cropBox).minX }
        if abs(point.y) > 1_000_000 { point.y = old.bounds(for: .cropBox).maxY }
        return PDFDestination(page: page, at: point.applying(Self.way(old)))
    }

    private func outline(_ old: PDFOutline, in copy: PDFDocument) -> PDFOutline {
        let new = PDFOutline()
        new.label = old.label
        new.isOpen = old.isOpen
        if let goal = old.destination, let target = destination(goal, in: copy) { new.destination = target }
        for number in 0..<old.numberOfChildren {
            if let child = old.child(at: number) { new.insertChild(outline(child, in: copy), at: new.numberOfChildren) }
        }
        return new
    }
}
