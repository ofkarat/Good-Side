// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import AVFoundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Blue covers, and a dark text in the lower right corner or everywhere.
private func recipe(_ covers: [Area] = [], text: String? = nil, everywhere: Bool = false, _ change: (inout SavingOptions) -> Void = { _ in }) -> Recipe {
    var options = SavingOptions(), mark = Mark()
    change(&options)
    (mark.text, mark.opacity, mark.angle, mark.isPattern) = (text ?? "", 100, 0, everywhere)
    return Recipe(veil: Veil(style: CoverStyle(kind: .solid, softness: 0, color: 0x0000FF), areas: covers), painter: text == nil ? nil : MarkPainter(mark: mark, logo: nil, isDark: true), options: options)
}

private let corner = Area(shape: .box, spot: Spot(x: 0.25, y: 0.25, width: 0.2, height: 0.2))

private func save(_ url: URL, _ recipe: Recipe, _ name: String) throws -> URL {
    let photo = try PhotoFile(url), type = photo.target(recipe), target = testRoot.appendingPathComponent(name).appendingPathExtension(type.preferredFilenameExtension ?? "jpg")
    try photo.save(to: target, as: type, recipe, progress: { _ in })
    return target
}

@MainActor func photoTests() async {
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), green = CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    /// Red with a green upper left quarter.
    let flag = drawn(400, 200) { context in
        context.setFillColor(red)
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        context.setFillColor(green)
        context.fill(CGRect(x: 0, y: 100, width: 200, height: 100))
    }

    await test("a photo is covered where it was asked for, and nowhere else") {
        let copy = try save(try write([flag], "flag.png", .png), recipe([corner]), "flag-copy"), points = try Points(copy)
        equal(copy.pathExtension, "png"); equal(points.width, 400); equal(points.height, 200)
        expect(isLike(points[0.25, 0.25], 0, 0, 255), "\(points[0.25, 0.25])"); expect(isLike(points[0.05, 0.1], 0, 255, 0), "\(points[0.05, 0.1])"); expect(isLike(points[0.8, 0.8], 255, 0, 0), "\(points[0.8, 0.8])")
    }
    await test("a photo taken with the camera on its side comes out upright") {
        // 6: the camera was turned to the right, so the picture has to be turned as well. The green part comes to the upper right corner.
        let source = try write([flag], "turned.jpg", .jpeg, [kCGImagePropertyOrientation: 6]), copy = try save(source, recipe([Area(shape: .box, spot: Spot(x: 0.25, y: 0.75, width: 0.2, height: 0.1))]), "turned-copy"), points = try Points(copy)
        equal(points.width, 200); equal(points.height, 400); equal(copy.pathExtension, UTType.jpeg.preferredFilenameExtension)
        expect(isLike(points[0.9, 0.1], 0, 255, 0, 40), "\(points[0.9, 0.1])"); expect(isLike(points[0.25, 0.75], 0, 0, 255, 40), "\(points[0.25, 0.75])"); expect(isLike(points[0.75, 0.9], 255, 0, 0, 40), "\(points[0.75, 0.9])")
        expect([nil, 1].contains((info(copy)[kCGImagePropertyOrientation] as? NSNumber)?.intValue))
    }
    await test("the place and the camera stay at home, unless they may go along") {
        let about: [CFString: Any] = [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 50.45, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 30.52, kCGImagePropertyGPSLongitudeRef: "E"], kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "secret"]]
        let source = try write([flag], "about.jpg", .jpeg, about)
        expect(info(source)[kCGImagePropertyGPSDictionary] != nil, "the original has it")
        expect(info(try save(source, recipe([corner]), "about-1"))[kCGImagePropertyGPSDictionary] == nil)
        expect(info(try save(source, recipe([corner]) { $0.removesInfo = false }, "about-2"))[kCGImagePropertyGPSDictionary] != nil)
    }
    await test("clear places of a PNG stay clear, and in a JPEG they become white") {
        let clear = drawn(100, 100, isClear: true) { context in
            context.setFillColor(red)
            context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
        }
        let source = try write([clear], "clear.png", .png)
        equal(try Points(try save(source, recipe([corner]), "clear-1"))[0.9, 0.9][3], 0)
        expect(isLike(try Points(try save(source, recipe([corner]) { $0.photoFormat = .jpeg }, "clear-2"))[0.9, 0.9], 255, 255, 255))
    }
    await test("a GIF goes on moving, at the same speed") {
        let frames = (0..<3).map { number in drawn(120, 80) { $0.setFillColor(CGColor(gray: 0.2 + 0.3 * CGFloat(number), alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 120, height: 80)) } }
        let source = try write(frames, "moves.gif", .gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2]]), copy = try save(source, recipe([corner]), "moves-copy")
        equal(try PhotoFile(copy).frames, 3)
        for frame in 0..<3 {
            let points = try Points(copy, frame: frame), gray = Int((0.2 + 0.3 * Double(frame)) * 255)
            expect(isLike(points[0.25, 0.25], 0, 0, 255, 30), "\(frame): \(points[0.25, 0.25])"); expect(isLike(points[0.8, 0.8], gray, gray, gray, 30), "\(frame): \(points[0.8, 0.8])")
            near((info(copy, frame)[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFDelayTime] as? Double ?? 0, 0.2, 0.001)
        }
    }
    await test("under the fog and the squares nothing is left to recognize") {
        let board = CIImage(cgImage: chessboard(600, 400)), cover = Area(shape: .box, spot: Spot(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
        for kind in [CoverStyle.Kind.fog, .pixels] {
            guard let image = Picture.drawn(CoverPainter.paint(Veil(style: CoverStyle(kind: kind, strength: 70, softness: 0), areas: [cover]), at: 0, on: board) { CIImage() }) else { return expect(false, "nothing drawn") }
            let points = Points(image)
            equal(points.width, 600); equal(points.height, 400)
            expect(points.roughness(0.4...0.6, 0.4...0.6) < 25, "\(kind): \(points.roughness(0.4...0.6, 0.4...0.6))"); expect(points.roughness(0.02...0.15, 0.1...0.9) > 100, "\(kind), outside")
        }
    }
    await test("an oval is an oval, and a turned bar is turned") {
        let gray = CIImage(cgImage: drawn(400, 400) { $0.setFillColor(CGColor(gray: 0.5, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 400, height: 400)) }), style = CoverStyle(kind: .solid, softness: 0, color: 0)
        func covered(_ shape: CoverShape, _ spot: Spot) -> Points? { Picture.drawn(CoverPainter.paint(Veil(style: style, areas: [Area(shape: shape, spot: spot)]), at: 0, on: gray) { CIImage() }).map(Points.init) }
        guard let oval = covered(.oval, Spot(x: 0.5, y: 0.5, width: 0.6, height: 0.3)), let bar = covered(.bar, Spot(x: 0.5, y: 0.5, width: 0.6, height: 0.1, turn: 45)) else { return expect(false, "nothing drawn") }
        expect(oval[0.5, 0.5][0] < 20 && oval[0.77, 0.5][0] < 20 && oval[0.5, 0.63][0] < 20 && oval[0.77, 0.62][0] > 100, "the corners of the box are open")
        // Clockwise: from the upper left to the lower right.
        expect(bar[0.36, 0.36][0] < 20 && bar[0.64, 0.64][0] < 20 && bar[0.64, 0.36][0] > 100 && bar[0.36, 0.64][0] > 100)
    }
}

@MainActor func videoTests() async {
    await test("a video: the cover and the mark are on it, the length and the sound are the same") {
        let source = try await film("film.mov"), video = try await VideoFile(source), copy = testRoot.appendingPathComponent("film-copy.mov")
        equal(video.size, CGSize(width: 640, height: 360)); near(video.length, 2, 0.1); near(video.rate, 30, 1)
        var area = corner
        area.end = 1
        try await video.save(to: copy, as: .mov, recipe([area], text: "KARAT", everywhere: true), progress: { _ in })
        let done = try await VideoFile(copy)
        equal(done.size, video.size); near(done.length, video.length, 0.1)
        equal(try await done.asset.loadTracks(withMediaType: .audio).count, 1, "the sound")
        let early = Points(try await done.picture(at: 0.3, side: 2000)), late = Points(try await done.picture(at: 1.7, side: 2000)), before = Points(try await video.picture(at: 1.7, side: 2000))
        expect(isLike(early[0.25, 0.25], 0, 0, 255, 45), "covered: \(early[0.25, 0.25])"); expect(late[0.25, 0.25][2] < 200, "open again: \(late[0.25, 0.25])")
        var written = 0
        for y in 0..<30 { for x in 0..<50 where late[(Double(x) + 0.5) / 50, (Double(y) + 0.5) / 30][0] < before[(Double(x) + 0.5) / 50, (Double(y) + 0.5) / 30][0] - 40 { written += 1 } }
        expect(written > 30, "the letters: \(written) points")
        func moments(_ film: VideoFile) throws -> [Double] {
            var moments: [Double] = []
            try film.frames(from: 0, to: 3, side: 200) { moments.append($1); return true }
            return moments
        }
        let old = try moments(video), new = try moments(done)
        equal(new.count, old.count, "no frame is lost"); near(Double(new.count), 60, 1)
        expect(zip(old, new).allSatisfy { abs($0 - $1) < 0.00001 }, "every frame has the time it had")
    }
    await test("a video taken upright stays upright") {
        let video = try await VideoFile(try await film("upright.mov", turned: true)), copy = testRoot.appendingPathComponent("upright-copy.mov")
        equal(video.size, CGSize(width: 360, height: 640)); equal(video.turn, .right)
        try await video.save(to: copy, as: .mov, recipe([Area(shape: .box, spot: Spot(x: 0.25, y: 0.1, width: 0.3, height: 0.1))]), progress: { _ in })
        let done = try await VideoFile(copy), points = Points(try await done.picture(at: 1, side: 2000))
        equal(done.size, video.size); equal(points.width, 360)
        expect(isLike(points[0.25, 0.1], 0, 0, 255, 45), "\(points[0.25, 0.1])"); expect(points[0.75, 0.9][2] < 200, "\(points[0.75, 0.9])")
    }
    await test("the cover follows, forwards and backwards") {
        let video = try await VideoFile(try await film("follow.mov")), side = 0.26 * 360 / 640
        let path = try Follower(file: video).follow(Spot(x: 0.5, y: 0.5, width: side, height: 0.26), at: 1, from: 0, to: video.length, progress: { _ in })
        expect(path.lostAfter == nil && path.lostBefore == nil, "\(path.lostAfter ?? -1) \(path.lostBefore ?? -1)")
        for time in [0.1, 0.5, 1, 1.5, 1.9] { near(path.moments.spot(at: time)?.x ?? 0, 0.2 + 0.6 * time * 30 / 59, 0.05, "at \(time)") }
        equal(path.moments.map(\.time), path.moments.map(\.time).sorted())
    }
    await test("painting a video leaves nothing behind in the memory") {
        let video = try await VideoFile(try await film("memory.mov")), copy = testRoot.appendingPathComponent("memory-copy.mov")
        var fog = recipe((0..<4).map { Area(shape: .oval, spot: Spot(x: 0.2 + Double($0) * 0.2, y: 0.5, width: 0.15, height: 0.3)) })
        fog.veil.style = CoverStyle()
        // The first time the graphics processor still learns what it has to do.
        var used: [Int] = []
        for _ in 0..<3 {
            try? FileManager.default.removeItem(at: copy)
            try await video.save(to: copy, as: .mov, fog, progress: { _ in })
            var numbers = malloc_statistics_t()
            malloc_zone_statistics(nil, &numbers)
            used.append(Int(numbers.size_in_use))
        }
        expect(used[2] - used[1] < 5_000_000, "\(used)")
    }
    await test("another scene is noticed, the same one is not") {
        let gray = [Int](repeating: 120, count: 2304), dark = [Int](repeating: 30, count: 2304)
        expect(Searcher.differs(gray, from: dark)); expect(!Searcher.differs(gray, from: gray.map { $0 + 9 }))
    }
}

@MainActor func documentTests() async {
    /// Two pages: the second one is turned and cut out of a larger sheet. Their corners have colors.
    func document() throws -> URL {
        let url = testRoot.appendingPathComponent("document.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 800)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw WorkFailure.unwritable }
        for number in 1...2 {
            context.beginPage(mediaBox: &box)
            context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            // The upper left corner of what is left of the second page after cutting.
            context.fill(number == 1 ? CGRect(x: 0, y: 700, width: 100, height: 100) : CGRect(x: 50, y: 600, width: 100, height: 100))
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.textPosition = CGPoint(x: 200, y: 400)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Secret \(number)", attributes: [.font: NSFont.systemFont(ofSize: 40)])), context)
            context.endPage()
        }
        context.closePDF()
        guard let pdf = PDFDocument(data: try Data(contentsOf: url)), let first = pdf.page(at: 0), let second = pdf.page(at: 1) else { throw WorkFailure.unreadable }
        second.setBounds(CGRect(x: 50, y: 100, width: 500, height: 600), for: .cropBox)
        second.rotation = 90
        let link = PDFAnnotation(bounds: CGRect(x: 200, y: 400, width: 100, height: 40), forType: .link, withProperties: nil)
        link.action = PDFActionURL(url: URL(string: "https://example.com")!)
        first.addAnnotation(link)
        guard pdf.write(to: url) else { throw WorkFailure.unwritable }
        return url
    }

    await test("a PDF: text stays text, links stay links, turned pages stand upright") {
        let file = try PDFFile(try document()), copy = testRoot.appendingPathComponent("document-copy.pdf")
        equal(file.size(of: 0), CGSize(width: 600, height: 800)); equal(file.size(of: 1), CGSize(width: 600, height: 500))
        try file.save(to: copy, recipe(text: "KARAT"), progress: { _ in })
        let done = try PDFFile(copy)
        equal(done.pages, 2); equal(done.size(of: 1), CGSize(width: 600, height: 500))
        expect(done.document.string?.contains("Secret 1") == true && done.document.string?.contains("KARAT") == true, "\(done.document.string ?? "")")
        equal(done.document.page(at: 0)?.annotations.compactMap { ($0.action as? PDFActionURL)?.url?.host }, ["example.com"])
        // Turned to the right, the red corner is in the upper right one.
        for pages in [file, done] {
            guard let first = pages.picture(of: 0, scale: 1).map(Points.init), let second = pages.picture(of: 1, scale: 1).map(Points.init) else { return expect(false, "no picture") }
            expect(isLike(first[0.03, 0.02], 255, 0, 0, 30), "\(first[0.03, 0.02])"); expect(isLike(second[0.98, 0.03], 255, 0, 0, 30), "\(second[0.98, 0.03])"); expect(!isLike(second[0.03, 0.03], 255, 0, 0, 30))
        }
    }
    await test("under a cover there is no text anybody could copy") {
        let file = try PDFFile(try document()), copy = testRoot.appendingPathComponent("covered.pdf")
        try file.save(to: copy, recipe([Area(shape: .box, spot: Spot(x: 0.45, y: 0.49, width: 0.4, height: 0.1), start: 0, end: 0)]), progress: { _ in })
        let done = try PDFFile(copy)
        equal(done.document.page(at: 0)?.string?.contains("Secret") ?? false, false); equal(done.document.page(at: 1)?.string?.contains("Secret 2"), true)
        expect(done.picture(of: 0, scale: 1).map(Points.init).map { isLike($0[0.45, 0.49], 0, 0, 255, 30) } ?? false)
    }
    await test("locked pages are pictures, with the mark and without the text") {
        let file = try PDFFile(try document()), copy = testRoot.appendingPathComponent("locked.pdf")
        try file.save(to: copy, recipe(text: "KARAT") { $0.locksPages = true }, progress: { _ in })
        equal((try PDFFile(copy).document.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines), "")
    }
    await test("a text becomes pages, and all of it is there") {
        let url = testRoot.appendingPathComponent("long.txt"), copy = testRoot.appendingPathComponent("long.pdf")
        try (1...200).map { "Line \($0)" }.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        equal(FileKind.of(url), .text)
        try TextFile(url).save(to: copy, recipe(text: "KARAT"), progress: { _ in })
        let done = try PDFFile(copy), text = done.document.string ?? ""
        expect(done.pages >= 3, "\(done.pages)"); expect(text.contains("Line 1\n") || text.contains("Line 1 "), "the first line"); expect(text.contains("Line 200"), "the last line"); expect(text.contains("KARAT"))
    }

    /// The smallest files Word, PowerPoint and Excel would open.
    func office(_ parts: [String: String]) throws -> Data {
        // An empty archive: only its end.
        var zip = try Zip(Data([0x50, 0x4B, 5, 6] + [UInt8](repeating: 0, count: 18)))
        for (name, text) in parts.sorted(by: { $0.key < $1.key }) { zip.set(name, text) }
        return zip.data
    }
    func isWell(_ data: Data) -> Bool { XMLParser(data: data).parse() }
    let kinds = "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>", links = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    await test("Word: every kind of page gets the mark, and pages of another size one of their own") {
        let w = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:r=\"\(links)\""
        let data = try office([
            "[Content_Types].xml": kinds,
            "word/document.xml": "<w:document \(w)><w:body><w:p><w:pPr><w:sectPr><w:headerReference w:type=\"default\" r:id=\"rId1\"/><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:titlePg/></w:sectPr></w:pPr></w:p><w:p/><w:sectPr><w:pgSz w:w=\"16838\" w:h=\"11906\"/></w:sectPr></w:body></w:document>",
            "word/_rels/document.xml.rels": "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(links)/header\" Target=\"header1.xml\"/></Relationships>",
            "word/header1.xml": "<w:hdr \(w)><w:p><w:r><w:t>Mine</w:t></w:r></w:p></w:hdr>",
        ])
        var file = try OfficeFile(data), sizes: [CGSize] = []
        try file.mark { sizes.append($0); return Data("picture".utf8) }
        let done = try Zip(file.data)
        equal(sizes.map { Int($0.width) }, [595, 841])
        expect(try done.text("word/header1.xml")?.contains("Mine") == true && done.text("word/header1.xml")?.contains("wp:anchor") == true, "the header of the user stays")
        equal(done.names.filter { $0.hasPrefix("word/goodSideHeader") && $0.hasSuffix(".xml") }.count, 2, "the first page, and the wide one")
        for name in done.names where !name.hasSuffix(".png") { expect(isWell(try done.contents(name) ?? Data()), name) }
        equal(try done.contents("word/media/goodSide1.png"), Data("picture".utf8))
    }
    await test("PowerPoint and Excel: every slide and every sheet") {
        let relation = { (kind: String, targets: [String]) in "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" + targets.enumerated().map { "<Relationship Id=\"rId\($0.offset + 1)\" Type=\"\(links)/\(kind)\" Target=\"\($0.element)\"/>" }.joined() + "</Relationships>" }
        let p = "xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"", x = "xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\""
        let slide = "<p:sld \(p)><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id=\"7\" name=\"\"/></p:nvGrpSpPr></p:spTree></p:cSld></p:sld>"
        var slides = try OfficeFile(try office(["[Content_Types].xml": kinds, "ppt/presentation.xml": "<p:presentation \(p)><p:sldSz cx=\"12192000\" cy=\"6858000\"/></p:presentation>",
                                                "ppt/_rels/presentation.xml.rels": relation("slide", ["slides/slide1.xml", "slides/slide2.xml"]), "ppt/slides/slide1.xml": slide, "ppt/slides/slide2.xml": slide]))
        var sheets = try OfficeFile(try office(["[Content_Types].xml": kinds, "xl/workbook.xml": "<workbook \(x)/>", "xl/_rels/workbook.xml.rels": relation("worksheet", ["worksheets/sheet1.xml"]),
                                                "xl/worksheets/sheet1.xml": "<worksheet \(x)><dimension ref=\"A1:D200\"/><sheetData/><pageMargins/><tableParts/></worksheet>"]))
        try slides.mark { size in equal(size, CGSize(width: 960, height: 540)); return Data() }
        try sheets.mark { size in equal(size, CGSize(width: 480, height: 1000)); return Data() }
        let one = try Zip(slides.data), two = try Zip(sheets.data)
        for number in 1...2 { expect(try one.text("ppt/slides/slide\(number).xml")?.contains("<p:cNvPr id=\"8\" name=\"Watermark\"/>") == true) }
        let sheet = try two.text("xl/worksheets/sheet1.xml") ?? "", drawing = try two.text("xl/drawings/goodSide1.xml") ?? ""
        expect((sheet.range(of: "<drawing")?.lowerBound ?? sheet.endIndex) < (sheet.range(of: "<tableParts")?.lowerBound ?? sheet.startIndex), "in the order Excel wants")
        equal(drawing.components(separatedBy: "<xdr:oneCellAnchor").count - 1, 3, "200 rows, three pictures one under another")
        for zip in [one, two] { for name in zip.names where !name.hasSuffix(".png") { expect(isWell(try zip.contents(name) ?? Data()), name) } }
    }
    await test("an archive: what goes in comes out, and a broken one is refused") {
        var zip = try Zip(Data([0x50, 0x4B, 5, 6] + [UInt8](repeating: 0, count: 18)))
        let long = Data(repeating: 65, count: 50_000), short = Data("x".utf8)
        zip.set("long.txt", long); zip.set("folder/short.txt", short); zip.set("empty", Data())
        let again = try Zip(zip.data)
        equal(again.names, ["long.txt", "folder/short.txt", "empty"]); equal(try again.contents("long.txt"), long); equal(try again.contents("folder/short.txt"), short); equal(try again.contents("empty"), Data()); equal(try again.contents("nothing"), nil)
        expect(zip.data.count < 1000, "pressed"); equal(Zip.sum(Data("123456789".utf8)), 0xCBF4_3926)
        // The archiver of macOS agrees.
        let url = testRoot.appendingPathComponent("archive.zip")
        try zip.data.write(to: url)
        equal(CommandLineTool.run("/usr/bin/unzip", ["-tqq", url.path]).status, 0)
        for data in [Data(), Data("no archive".utf8), zip.data.prefix(300)] {
            do {
                _ = try Zip(Data(data))
                expect(false, "accepted")
            } catch {}
        }
    }
}

@MainActor func savingTests() async {
    let name = "com.ofkarat.goodside.tests.saving", defaults = UserDefaults(suiteName: name)!

    await test("which files Good Side takes") {
        for (ending, kind) in ["jpg": FileKind.photo, "HEIC": .photo, "webp": .photo, "gif": .photo, "mov": .video, "mp4": .video, "pdf": .pdf, "docx": .office, "XLSX": .office, "pptx": .office, "txt": .text, "rtf": .text, "doc": .text] {
            equal(FileKind.of(URL(fileURLWithPath: "/tmp/file.\(ending)")), kind, ending)
        }
        for ending in ["zip", "app", "mp3", "svg", ""] { equal(FileKind.of(URL(fileURLWithPath: "/tmp/file.\(ending)")), nil, ending) }
        expect(FileKind.isApples(URL(fileURLWithPath: "/tmp/file.pages")))
    }
    await test("a folder gives everything suitable inside, in the order of Finder") {
        let folder = testRoot.appendingPathComponent("Folder/Inside")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["b 10.txt", "b 9.txt", "a.zip", ".hidden.txt"] { try Data("x".utf8).write(to: folder.appendingPathComponent(name)) }
        equal(FileKind.gather([folder.deletingLastPathComponent()]).map(\.lastPathComponent), ["b 9.txt", "b 10.txt"])
    }
    await test("only the pictures needed last stay in the memory, the others are read again") {
        Shown.forget()
        let files = try (0..<7).map { FileItem(try write([chessboard(60 + 2 * $0, 40)], "many \($0).png", .png), .photo) }
        for file in files { await file.open() }
        equal(files.map { Shown.picture(of: $0.id) != nil }, [false, false, false, true, true, true, true])
        equal(await files[0].picture()?.width, 60); equal(files.map { Shown.picture(of: $0.id) != nil }.filter { $0 }.count, 4)
        Shown.forget()
    }
    await test("a copy never takes the name of another file") {
        let folder = testRoot.appendingPathComponent("Names")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        equal(Saver.free(folder, "photo-good", "jpg").lastPathComponent, "photo-good.jpg")
        for name in ["photo-good.jpg", "photo-good 2.jpg"] { try Data().write(to: folder.appendingPathComponent(name)) }
        equal(Saver.free(folder, "photo-good", "jpg").lastPathComponent, "photo-good 3.jpg")
        equal(Saver.clean("-a/b:c\n"), "-abc")
    }
    await test("from the list to the finished copy: the original stays as it was") {
        defaults.removePersistentDomain(forName: name)
        let settings = Settings(defaults: defaults)
        settings.mark.text = "KARAT"
        settings.mark.isPattern = false
        settings.parts = []
        let desk = Desk(settings: settings), source = try write([chessboard(300, 200)], "whole way.png", .png), before = try Data(contentsOf: source)
        desk.library.begin(with: .mark)
        desk.library.add([source])
        equal(desk.library.deeds, [.mark], "an empty list begins with what the page is for")
        expect(await until { desk.library.file?.phase == .ready })
        desk.library.addArea(.box)
        expect(desk.library.does(.blur), "a cover switches the blur on"); equal(desk.library.file?.choice.areas.count, 1)
        desk.library.undo.undo()
        equal(desk.library.file?.choice.areas.count, 0, "taken back")
        desk.library.addArea(.oval)
        desk.saver.save(desk.library.files)
        expect(await until { !desk.saver.isBusy })
        guard case .done(let copy) = desk.library.file?.saving else { return expect(false, "\(String(describing: desk.library.file?.saving))") }
        equal(copy.lastPathComponent, "whole way-good.png"); equal(copy.deletingLastPathComponent().path, source.deletingLastPathComponent().path)
        equal(try Data(contentsOf: source), before); equal(desk.saver.results, [copy])
        expect(try Points(copy).roughness(0.47...0.53, 0.45...0.55) < 60, "covered in the middle")
        defaults.removePersistentDomain(forName: name)
    }
    await test("a picture for the watermark: a copy is kept") {
        let source = try write([drawn(50, 50, isClear: true) { $0.setFillColor(CGColor(gray: 0, alpha: 1)); $0.fill(CGRect(x: 10, y: 10, width: 30, height: 30)) }], "logo.png", .png)
        try Logo.take(source)
        try FileManager.default.removeItem(at: source)
        Logo.forget()
        equal(Logo.image?.width, 50); equal(Logo.image.map { Points($0)[0.02, 0.02][3] }, 0, "clear stays clear")
    }
    await test("the network is used for new versions and for nothing else, and nobody else is asked for help") {
        let code = try sources()
        for (file, text) in code where text.contains("URLSession") || text.contains("NWConnection") { expect(["UpdateSource.swift", "UpdateInstaller.swift"].contains(file), file) }
        for (file, text) in code where text.contains("Downloader(") { equal(file, "UpdateInstaller.swift") }
        for (file, text) in code { expect(!text.contains("import CoreML"), file) }
    }
}
