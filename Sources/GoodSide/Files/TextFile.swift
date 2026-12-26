// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// A file that is only a text: TXT, RTF, an old Word document. It is laid out on pages and becomes a PDF.
final class TextFile {
    let paper: CGSize
    private let margin: NSEdgeInsets
    private let storage: NSTextStorage
    private let layout = NSLayoutManager()
    /// The signs of each page.
    private var pages: [NSRange] = []

    init(_ url: URL) throws {
        var about: NSDictionary?
        let plain: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]
        guard let text = try? NSAttributedString(url: url, options: [.defaultAttributes: plain], documentAttributes: &about) else { throw WorkFailure.unreadable }
        let size = (about?[NSAttributedString.DocumentAttributeKey.paperSize] as? NSValue)?.sizeValue
        paper = size.flatMap { $0.width > 100 && $0.height > 100 ? $0 : nil } ?? Self.usualPaper
        func edge(_ key: NSAttributedString.DocumentAttributeKey) -> CGFloat { (about?[key] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 64 }
        margin = NSEdgeInsets(top: edge(.topMargin), left: edge(.leftMargin), bottom: edge(.bottomMargin), right: edge(.rightMargin))

        storage = NSTextStorage(attributedString: text.length > 0 ? text : NSAttributedString(string: " "))
        storage.addLayoutManager(layout)
        let room = CGSize(width: max(80, paper.width - margin.left - margin.right), height: max(80, paper.height - margin.top - margin.bottom))
        while true {
            let container = NSTextContainer(size: room)
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            let signs = layout.glyphRange(for: container)
            // Something that fits on no page would go on forever.
            guard signs.length > 0 else { break }
            pages.append(signs)
            if NSMaxRange(signs) >= layout.numberOfGlyphs { break }
        }
    }

    /// Letter in America, A4 everywhere else.
    private static var usualPaper: CGSize {
        ["US", "CA", "MX", "PH", "CO", "CL", "VE"].contains(Locale.current.region?.identifier ?? "") ? CGSize(width: 612, height: 792) : CGSize(width: 595, height: 842)
    }

    /// Black on white, whatever the colors of the Mac are.
    private func draw(_ page: NSRange, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: paper.height)
        context.scaleBy(x: 1, y: -1)
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        (NSAppearance(named: .aqua) ?? .currentDrawing()).performAsCurrentDrawingAppearance {
            let corner = CGPoint(x: margin.left, y: margin.top)
            layout.drawBackground(forGlyphRange: page, at: corner)
            layout.drawGlyphs(forGlyphRange: page, at: corner)
        }
        NSGraphicsContext.current = before
        context.restoreGState()
    }

    func save(to url: URL, _ recipe: Recipe, progress: (Double) -> Void) throws {
        guard let context = CGContext(url as CFURL, mediaBox: nil, [kCGPDFContextCreator: "Good Side"] as CFDictionary) else { throw WorkFailure.unwritable }
        var box = CGRect(origin: .zero, size: paper)
        for (number, page) in pages.enumerated() {
            try Task.checkCancellation()
            autoreleasepool {
                context.beginPage(mediaBox: &box)
                draw(page, in: context)
                recipe.painter?.draw(in: context, size: paper)
                context.endPage()
            }
            progress(Double(number + 1) / Double(pages.count))
        }
        context.closePDF()
    }

    /// The first page.
    func picture(scale: CGFloat) -> CGImage? {
        guard let first = pages.first, let context = CGContext(data: nil, width: Int(paper.width * scale), height: Int(paper.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: Picture.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        draw(first, in: context)
        return context.makeImage()
    }
}
