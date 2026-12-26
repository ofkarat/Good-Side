// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// Puts a picture with the watermark on every page of a Word document, every slide of a presentation and every sheet of a table.
/// The file stays what it was: everything in it can be edited as before.
struct OfficeFile {
    enum Kind { case words, slides, tables }
    enum Failure: Error { case unknownKind }

    let kind: Kind
    private var archive: Zip
    private var pictures: [String: String] = [:]

    init(_ data: Data) throws {
        archive = try Zip(data)
        if archive.names.contains("word/document.xml") { kind = .words } else if archive.names.contains("ppt/presentation.xml") { kind = .slides } else if archive.names.contains("xl/workbook.xml") { kind = .tables } else { throw Failure.unknownKind }
    }

    var data: Data { archive.data }

    /// "picture" draws the watermark for a page of the given size, in points, and gives it as a PNG file.
    mutating func mark(_ picture: (CGSize) throws -> Data) throws {
        switch kind {
        case .words: try markWords(picture)
        case .slides: try markSlides(picture)
        case .tables: try markTables(picture)
        }
        try allow("png", "image/png")
    }

    // MARK: Word

    private struct Section {
        var size = CGSize(width: 612, height: 792)
        /// The kind of page and the mark of its header.
        var headers: [String: String] = [:]
        var hasOwnFirstPage = false
    }

    private mutating func markWords(_ picture: (CGSize) throws -> Data) throws {
        guard var text = try archive.text("word/document.xml") else { throw Failure.unknownKind }
        let w = Self.prefix(of: "document", in: text)
        if Self.sections(text, w).isEmpty {
            // No word about the pages at all: the usual one is written down.
            let end = text.range(of: "</\(w)body>", options: .backwards)?.lowerBound ?? text.endIndex
            text.insert(contentsOf: "<\(w)sectPr></\(w)sectPr>", at: end)
        }
        let start = "word/document.xml", links = try links(start), places = Self.sections(text, w), sections = places.map { Self.section(String(text[$0]), w) }
        let settings = try archive.text("word/settings.xml") ?? "", differs = Self.isOn("evenAndOddHeaders", in: settings, Self.prefix(of: "settings", in: settings))

        /// The headers in force, by the kind of page: a section without one of its own has that of the section before.
        var now: [String: String] = [:]
        /// A header as it was, by its link, and the same header for pages of other sizes, by the link and the size.
        var plain: [String: String] = [:], ready: [String: String] = [:], source: [String: String] = [:]
        var changed = sections.map { _ in [(kind: String, link: String)]() }
        for (number, section) in sections.enumerated() {
            now.merge(section.headers) { $1 }
            for kind in ["default"] + (section.hasOwnFirstPage ? ["first"] : []) + (differs ? ["even"] : []) {
                let old = now[kind], root = old.map { source[$0] ?? $0 } ?? "none " + kind, key = "\(root) \(section.size.width) \(section.size.height)"
                if ready[key] == nil {
                    let target = links.first { $0.id == root }.map { Self.path($0.target, from: start) }
                    var name = target ?? "", header = try plain[root] ?? target.flatMap { try archive.text($0) }
                    let isNew = header == nil || plain[root] != nil
                    plain[root] = header ?? Self.emptyHeader
                    if isNew {
                        // Nothing there yet, or it is made for pages of another size already.
                        name = "word/goodSideHeader\((1...).first { !archive.names.contains("word/goodSideHeader\($0).xml") }!).xml"
                        if let target, let own = try archive.contents(Self.linksFile(target)) { archive.set(Self.linksFile(name), own) }
                        archive.set(name, "")
                        try allow(name: name, "application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml")
                    }
                    let id = try connect(name, to: try add(picture, section.size, folder: "word/media"), kind: "image")
                    header = Self.inserted(Self.wordPicture(id, section.size, number: 9_000 + archive.names.count), into: plain[root] ?? "", Self.prefix(of: "hdr", in: plain[root] ?? ""))
                    archive.set(name, header ?? "")
                    let link = isNew ? try connect(start, to: name, kind: "header") : root
                    ready[key] = link
                    source[link] = root
                }
                guard let link = ready[key], link != old else { continue }
                now[kind] = link
                changed[number].append((kind, link))
            }
        }
        // From the last to the first: the places before a change stay where they are.
        for (place, changes) in zip(places, changed).reversed() where !changes.isEmpty {
            var own = String(text[place]), references = ""
            for (kind, link) in changes {
                own = own.replacingOccurrences(of: "<\(w)headerReference(?=[^>]*\\s\(w)type=\"\(kind)\")[^>]*/>", with: "", options: .regularExpression)
                references += "<\(w)headerReference xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" \(w)type=\"\(kind)\" r:id=\"\(link)\"/>"
            }
            if own.hasSuffix("/>"), !own.contains("</") { own = own.dropLast(2) + "></\(w)sectPr>" }
            if let open = own.firstIndex(of: ">") { own.insert(contentsOf: references, at: own.index(after: open)) }
            text.replaceSubrange(place, with: own)
        }
        archive.set(start, text)
    }

    private static let emptyHeader = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:hdr xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:p><w:pPr><w:spacing w:before=\"0\" w:after=\"0\"/></w:pPr></w:p></w:hdr>"

    /// The parts of the document with pages of their own. What a page was like before a tracked change does not count.
    private static func sections(_ text: String, _ w: String) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = [], place = text.startIndex
        while let start = text.range(of: "<\(w)sectPr(?=[\\s/>])", options: .regularExpression, range: place..<text.endIndex) {
            guard let close = text.range(of: ">", range: start.upperBound..<text.endIndex) else { break }
            if text[text.index(before: close.lowerBound)] == "/" {
                found.append(start.lowerBound..<close.upperBound)
                place = close.upperBound
                continue
            }
            guard var end = text.range(of: "</\(w)sectPr>", range: close.upperBound..<text.endIndex) else { break }
            // The former properties stand inside the present ones.
            if text.range(of: "<\(w)sectPrChange", range: close.upperBound..<end.lowerBound) != nil, let outer = text.range(of: "</\(w)sectPr>", range: end.upperBound..<text.endIndex) { end = outer }
            found.append(start.lowerBound..<end.upperBound)
            place = end.upperBound
        }
        return found
    }

    private static func section(_ text: String, _ w: String) -> Section {
        var section = Section()
        let now = text.range(of: "<\(w)sectPrChange").map { String(text[..<$0.lowerBound]) } ?? text
        if let size = tags("\(w)pgSz", in: now).first, let width = value("\(w)w", in: size).flatMap(Double.init), let height = value("\(w)h", in: size).flatMap(Double.init), width > 0, height > 0 {
            section.size = CGSize(width: width / 20, height: height / 20)
        }
        for header in tags("\(w)headerReference", in: now) {
            if let id = value("[A-Za-z0-9]+:id", in: header) { section.headers[value("\(w)type", in: header) ?? "default"] = id }
        }
        section.hasOwnFirstPage = isOn("titlePg", in: now, w)
        return section
    }

    /// A switch of the format: it is on when it is there, unless its value says no.
    private static func isOn(_ name: String, in text: String, _ prefix: String) -> Bool {
        guard let tag = tags(prefix + name, in: text).first else { return false }
        return !["0", "false", "off"].contains(value("\(prefix)val", in: tag) ?? "1")
    }

    /// The picture goes into the last line of the header: a line of its own would move the text of the page.
    private static func inserted(_ picture: String, into header: String, _ w: String) -> String {
        var header = header
        let run = "<\(w)r><\(w)drawing>" + picture + "</\(w)drawing></\(w)r>"
        let empty = header.range(of: "<\(w)p(\\s[^>]*)?/>(?![\\s\\S]*<\(w)p[\\s/>])", options: .regularExpression), end = header.range(of: "</\(w)p>", options: .backwards)
        if let empty, end.map({ $0.lowerBound < empty.lowerBound }) ?? true {
            header.replaceSubrange(empty, with: header[empty].dropLast(2) + ">" + run + "</\(w)p>")
        } else if let end {
            header.insert(contentsOf: run, at: end.lowerBound)
        } else if let end = header.range(of: "</\(w)hdr>", options: .backwards) {
            header.insert(contentsOf: "<\(w)p>" + run + "</\(w)p>", at: end.lowerBound)
        }
        return header
    }

    private static func wordPicture(_ id: String, _ size: CGSize, number: Int) -> String {
        let extent = extent(size)
        return "<wp:anchor xmlns:wp=\"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing\" distT=\"0\" distB=\"0\" distL=\"0\" distR=\"0\" simplePos=\"0\" relativeHeight=\"251658240\" behindDoc=\"1\" locked=\"1\" layoutInCell=\"0\" allowOverlap=\"1\">"
            + "<wp:simplePos x=\"0\" y=\"0\"/><wp:positionH relativeFrom=\"page\"><wp:posOffset>0</wp:posOffset></wp:positionH><wp:positionV relativeFrom=\"page\"><wp:posOffset>0</wp:posOffset></wp:positionV>"
            + "<wp:extent \(extent)/><wp:effectExtent l=\"0\" t=\"0\" r=\"0\" b=\"0\"/><wp:wrapNone/><wp:docPr id=\"\(number)\" name=\"Watermark\"/><wp:cNvGraphicFramePr/>"
            + "<a:graphic xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/picture\">"
            + "<pic:pic xmlns:pic=\"http://schemas.openxmlformats.org/drawingml/2006/picture\"><pic:nvPicPr><pic:cNvPr id=\"\(number)\" name=\"Watermark\"/><pic:cNvPicPr/></pic:nvPicPr>"
            + "<pic:blipFill>\(blip(id))</pic:blipFill><pic:spPr>\(place(extent))</pic:spPr></pic:pic></a:graphicData></a:graphic></wp:anchor>"
    }

    // MARK: PowerPoint

    private mutating func markSlides(_ picture: (CGSize) throws -> Data) throws {
        let start = "ppt/presentation.xml", text = try archive.text(start) ?? ""
        var size = CGSize(width: 720, height: 405)
        if let tag = Self.tags("\(Self.prefix(of: "presentation", in: text))sldSz", in: text).first, let width = Self.value("cx", in: tag).flatMap(Double.init), let height = Self.value("cy", in: tag).flatMap(Double.init), width > 0, height > 0 {
            size = CGSize(width: width / 12_700, height: height / 12_700)
        }
        for link in try links(start) where link.kind.hasSuffix("/slide") {
            let name = Self.path(link.target, from: start)
            guard var slide = try archive.text(name) else { continue }
            let p = Self.prefix(of: "sld", in: slide)
            guard var end = slide.range(of: "</\(p)spTree>", options: .backwards)?.lowerBound else { continue }
            // Notes for other programs always stand last.
            if slide[..<end].hasSuffix("</\(p)extLst>"), let extras = slide.range(of: "<\(p)extLst", options: .backwards, range: slide.startIndex..<end) { end = extras.lowerBound }
            let id = try connect(name, to: try add(picture, size, folder: "ppt/media"), kind: "image"), number = Self.free(in: slide)
            slide.insert(contentsOf: "<p:pic xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"><p:nvPicPr><p:cNvPr id=\"\(number)\" name=\"Watermark\"/>"
                + "<p:cNvPicPr>\(Self.locks)</p:cNvPicPr><p:nvPr userDrawn=\"1\"/></p:nvPicPr><p:blipFill>\(Self.blip(id))</p:blipFill><p:spPr>\(Self.place(Self.extent(size)))</p:spPr></p:pic>", at: end)
            archive.set(name, slide)
        }
    }

    // MARK: Excel

    private static let main = "http://schemas.openxmlformats.org/drawingml/2006/main", sheets = "http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing"
    /// What has to stand after the drawing in a sheet.
    private static let afterDrawing = ["legacyDrawing", "legacyDrawingHF", "drawingHF", "picture", "oleObjects", "controls", "webPublishItems", "tableParts", "extLst"]

    private mutating func markTables(_ picture: (CGSize) throws -> Data) throws {
        let book = "xl/workbook.xml"
        for link in try links(book) where link.kind.hasSuffix("/worksheet") {
            let name = Self.path(link.target, from: book)
            guard var sheet = try archive.text(name) else { continue }
            let x = Self.prefix(of: "worksheet", in: sheet)
            var drawing = "", drawingName = ""
            if let tag = Self.tags("\(x)drawing", in: sheet).first, let id = Self.value("[A-Za-z0-9]+:id", in: tag), let old = try links(name).first(where: { $0.id == id }) {
                drawingName = Self.path(old.target, from: name)
                drawing = try archive.text(drawingName) ?? ""
            }
            if drawing.isEmpty {
                let number = (1...).first { !archive.names.contains("xl/drawings/goodSide\($0).xml") }!
                drawingName = "xl/drawings/goodSide\(number).xml"
                drawing = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<xdr:wsDr xmlns:xdr=\"\(Self.sheets)\" xmlns:a=\"\(Self.main)\"></xdr:wsDr>"
                archive.set(drawingName, drawing)
                try allow(name: drawingName, "application/vnd.openxmlformats-officedocument.drawing+xml")
                let id = try connect(name, to: drawingName, kind: "drawing")
                let places = Self.afterDrawing.compactMap { sheet.range(of: "<\(x)\($0)[\\s/>]", options: [.regularExpression, .backwards])?.lowerBound }
                guard let end = places.min() ?? sheet.range(of: "</\(x)worksheet>", options: .backwards)?.lowerBound else { continue }
                sheet.insert(contentsOf: "<\(x)drawing xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:id=\"\(id)\"/>", at: end)
                archive.set(name, sheet)
            }
            let (piece, corners) = SheetSize(sheet, x).cover
            let id = try connect(drawingName, to: try add(picture, piece, folder: "xl/media"), kind: "image"), d = Self.prefix(of: "wsDr", in: drawing)
            if drawing.range(of: "<\(d)wsDr[^>]*/>", options: .regularExpression) != nil { drawing = drawing.replacingOccurrences(of: "/>", with: "></\(d)wsDr>") }
            guard let end = drawing.range(of: "</\(d)wsDr>", options: .backwards)?.lowerBound else { continue }
            var number = Self.free(in: drawing), anchors = ""
            for corner in corners {
                anchors += "<xdr:oneCellAnchor xmlns:xdr=\"\(Self.sheets)\" xmlns:a=\"\(Self.main)\"><xdr:from><xdr:col>\(corner.column)</xdr:col><xdr:colOff>\(corner.across)</xdr:colOff><xdr:row>\(corner.row)</xdr:row><xdr:rowOff>\(corner.down)</xdr:rowOff></xdr:from><xdr:ext \(Self.extent(piece))/>"
                    + "<xdr:pic><xdr:nvPicPr><xdr:cNvPr id=\"\(number)\" name=\"Watermark\"/><xdr:cNvPicPr>\(Self.locks)</xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill>\(Self.blip(id))</xdr:blipFill>"
                    + "<xdr:spPr>\(Self.place(Self.extent(piece)))</xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>"
                number += 1
            }
            drawing.insert(contentsOf: anchors, at: end)
            archive.set(drawingName, drawing)
        }
    }

    /// How wide the columns and how high the rows of a sheet are, in points.
    private struct SheetSize {
        private var widths: [Int: Double] = [:], heights: [Int: Double] = [:]
        private var width = 48.0, height = 15.0
        private var columns = 1, rows = 1

        init(_ sheet: String, _ x: String) {
            if let tag = OfficeFile.tags("\(x)sheetFormatPr", in: sheet).first {
                height = OfficeFile.value("defaultRowHeight", in: tag).flatMap(Double.init) ?? height
                if let own = OfficeFile.value("defaultColWidth", in: tag).flatMap(Double.init) { width = Self.points(own) }
            }
            for tag in OfficeFile.tags("\(x)col", in: sheet) {
                guard let first = OfficeFile.value("min", in: tag).flatMap(Int.init), let last = OfficeFile.value("max", in: tag).flatMap(Int.init), let own = OfficeFile.value("width", in: tag).flatMap(Double.init), first > 0 else { continue }
                for column in first...max(first, min(last, 400)) { widths[column - 1] = OfficeFile.value("hidden", in: tag) == "1" ? 0 : Self.points(own) }
            }
            for tag in OfficeFile.tags("\(x)row", in: sheet) {
                guard let number = OfficeFile.value("r", in: tag).flatMap(Int.init), number > 0 else { continue }
                rows = max(rows, number)
                if OfficeFile.value("hidden", in: tag) == "1" { heights[number - 1] = 0 } else if let own = OfficeFile.value("ht", in: tag).flatMap(Double.init) { heights[number - 1] = own }
            }
            for tag in OfficeFile.tags("\(x)dimension", in: sheet) {
                guard let last = OfficeFile.value("ref", in: tag)?.split(separator: ":").last else { continue }
                columns = max(columns, last.prefix { $0.isLetter }.unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 })
                rows = max(rows, Int(last.drop { $0.isLetter }) ?? 1)
            }
            columns = min(columns, 400)
        }

        /// From the width in letters.
        private static func points(_ letters: Double) -> Double { (letters * 7 + 5) * 0.75 }

        /// The cell a picture begins in, and how far inside it, in the units of the format.
        typealias Corner = (column: Int, across: Int, row: Int, down: Int)

        /// As many pictures of one size as cover everything that is written, and one page at least. They do not stand out farther:
        /// that would be printed on pages of its own.
        var cover: (piece: CGSize, corners: [Corner]) {
            func places(_ count: Int, _ length: (Int) -> Double, least: Double, most: Int) -> (piece: Double, starts: [(Int, Int)]) {
                let whole = max(least, (0..<count).reduce(0) { $0 + length($1) }), parts = Int((whole / 1080).rounded(.up)), piece = (whole / Double(parts)).rounded()
                return (piece, (0..<min(most, parts)).map { number in
                    var rest = Double(number) * piece, cell = 0
                    while cell < count - 1, rest >= length(cell) {
                        rest -= length(cell)
                        cell += 1
                    }
                    return (cell, Int(rest * 12_700))
                })
            }
            // What A4 and Letter have in common, without their margins.
            let across = places(columns, { widths[$0] ?? width }, least: 480, most: 6), down = places(rows, { heights[$0] ?? height }, least: 640, most: 60)
            return (CGSize(width: across.piece, height: down.piece), down.starts.flatMap { row in across.starts.map { ($0.0, $0.1, row.0, row.1) } })
        }
    }

    // MARK: Pictures and links

    private static let locks = "<a:picLocks xmlns:a=\"\(main)\" noGrp=\"1\" noSelect=\"1\" noRot=\"1\" noChangeAspect=\"1\" noMove=\"1\" noResize=\"1\"/>"

    /// In the units of the format: 12 700 to a point.
    private static func extent(_ size: CGSize) -> String { "cx=\"\(Int((size.width * 12_700).rounded()))\" cy=\"\(Int((size.height * 12_700).rounded()))\"" }
    private static func place(_ extent: String) -> String { "<a:xfrm xmlns:a=\"\(main)\"><a:off x=\"0\" y=\"0\"/><a:ext \(extent)/></a:xfrm><a:prstGeom xmlns:a=\"\(main)\" prst=\"rect\"><a:avLst/></a:prstGeom>" }
    private static func blip(_ id: String) -> String {
        "<a:blip xmlns:a=\"\(main)\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"\(id)\"/><a:stretch xmlns:a=\"\(main)\"><a:fillRect/></a:stretch>"
    }

    /// Pages of the same size share one picture. The answer is its place in the archive.
    private mutating func add(_ picture: (CGSize) throws -> Data, _ size: CGSize, folder: String) throws -> String {
        let key = "\(size.width) \(size.height)"
        if let ready = pictures[key] { return ready }
        let number = (1...).first { !archive.names.contains("\(folder)/goodSide\($0).png") }!, name = "\(folder)/goodSide\(number).png"
        archive.set(name, try picture(size))
        pictures[key] = name
        return name
    }

    private struct Link {
        let id, kind, target: String
    }

    /// "word/document.xml" → "word/_rels/document.xml.rels"
    private static func linksFile(_ name: String) -> String {
        let path = name as NSString
        return (path.deletingLastPathComponent as NSString).appendingPathComponent("_rels/" + path.lastPathComponent + ".rels")
    }

    private func links(_ name: String) throws -> [Link] {
        guard let text = try archive.text(Self.linksFile(name)) else { return [] }
        return Self.tags("(?:[A-Za-z0-9]+:)?Relationship", in: text).compactMap { tag in
            guard let id = Self.value("Id", in: tag), let kind = Self.value("Type", in: tag), let target = Self.value("Target", in: tag) else { return nil }
            return Link(id: id, kind: kind, target: target)
        }
    }

    /// Where a link leads to: "../media/image1.png" from "ppt/slides/slide1.xml" is "ppt/media/image1.png".
    private static func path(_ target: String, from name: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var parts = name.split(separator: "/").dropLast().map(String.init)
        for part in target.split(separator: "/") {
            if part == ".." { if !parts.isEmpty { parts.removeLast() } } else if part != "." { parts.append(String(part)) }
        }
        return parts.joined(separator: "/")
    }

    /// Writes a link from one part of the file to another down and gives its name. The same link is not written twice.
    private mutating func connect(_ name: String, to target: String, kind: String) throws -> String {
        let old = try links(name), type = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/" + kind
        if let ready = old.first(where: { $0.target == "/" + target }) { return ready.id }
        let id = (1...).lazy.map { "rIdGoodSide\($0)" }.first { id in !old.contains { $0.id == id } }!
        let link = "<Relationship xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\" Id=\"\(id)\" Type=\"\(type)\" Target=\"/\(target)\"/>"
        var text = try archive.text(Self.linksFile(name)) ?? ""
        if let end = text.range(of: "</(?:[A-Za-z0-9]+:)?Relationships>", options: [.regularExpression, .backwards]) {
            text.insert(contentsOf: link, at: end.lowerBound)
        } else {
            text = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" + link + "</Relationships>"
        }
        archive.set(Self.linksFile(name), text)
        return id
    }

    // MARK: The list of kinds

    private static let kinds = "[Content_Types].xml"

    /// Files with this ending are of this kind.
    private mutating func allow(_ ending: String, _ type: String) throws {
        guard let text = try archive.text(Self.kinds), !Self.tags("(?:[A-Za-z0-9]+:)?Default", in: text).contains(where: { Self.value("Extension", in: $0)?.lowercased() == ending }) else { return }
        // The endings come before the single files.
        guard let open = text.range(of: "<(?:[A-Za-z0-9]+:)?Types[^>]*>", options: .regularExpression) else { throw Failure.unknownKind }
        archive.set(Self.kinds, text.replacingCharacters(in: open.upperBound..<open.upperBound, with: "<Default xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\" Extension=\"\(ending)\" ContentType=\"\(type)\"/>"))
    }

    private mutating func allow(name: String, _ type: String) throws {
        guard let text = try archive.text(Self.kinds), let end = text.range(of: "</(?:[A-Za-z0-9]+:)?Types>", options: [.regularExpression, .backwards]) else { throw Failure.unknownKind }
        archive.set(Self.kinds, text.replacingCharacters(in: end.lowerBound..<end.lowerBound, with: "<Override xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\" PartName=\"/\(name)\" ContentType=\"\(type)\"/>"))
    }

    // MARK: Reading the text of the format

    /// Programs name the same things differently: "w:document" and "ns0:document". The answer is "w:", or nothing.
    private static func prefix(of root: String, in text: String) -> String {
        guard let match = text.range(of: "<(?:[A-Za-z0-9_]+:)?\(root)(?=[\\s>/])", options: .regularExpression) else { return "" }
        return String(text[match].dropFirst().dropLast(root.count))
    }

    /// The beginnings of all elements with this name, with everything written in them.
    fileprivate static func tags(_ name: String, in text: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: "<\(name)(?=[\\s/>])[^>]*>") else { return [] }
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    fileprivate static func value(_ name: String, in tag: String) -> String? {
        guard let pattern = try? NSRegularExpression(pattern: "\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')"), let match = pattern.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        return (Range(match.range(at: 1), in: tag) ?? Range(match.range(at: 2), in: tag)).map { String(tag[$0]) }
    }

    /// A number no other picture of the page has.
    private static func free(in text: String) -> Int { (tags("(?:[A-Za-z0-9]+:)?cNvPr", in: text).compactMap { value("id", in: $0).flatMap(Int.init) }.max() ?? 1) + 1 }
}
