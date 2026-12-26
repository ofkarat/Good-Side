// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation
import UniformTypeIdentifiers

enum FileKind: String {
    case photo, video, pdf
    /// Word, Excel and PowerPoint: the mark goes into the file itself, and it can still be edited.
    case office
    /// Files that are only a text. They become a PDF.
    case text

    var canBeCovered: Bool { self == .photo || self == .video || self == .pdf }

    private static let officeEndings = ["docx", "docm", "pptx", "pptm", "ppsx", "xlsx", "xlsm"]
    /// Apple's own documents have to be saved as a PDF first.
    private static let appleEndings = ["pages", "numbers", "key"]

    static func isApples(_ url: URL) -> Bool { appleEndings.contains(url.pathExtension.lowercased()) }

    static func type(of url: URL) -> UTType? {
        (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType ?? UTType(filenameExtension: url.pathExtension)
    }

    /// Nil: Good Side cannot do anything with it.
    static func of(_ url: URL) -> FileKind? {
        if officeEndings.contains(url.pathExtension.lowercased()) { return .office }
        guard let type = type(of: url) else { return nil }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image), !type.conforms(to: .svg), !type.conforms(to: .icns) { return .photo }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        let texts = [UTType.plainText, .rtf, .rtfd, UTType("com.microsoft.word.doc"), UTType("org.oasis-open.opendocument.text")].compactMap { $0 }
        return texts.contains(where: type.conforms) ? .text : nil
    }

    /// The files themselves, and everything suitable inside the folders among them, in the order of Finder.
    static func gather(_ urls: [URL], most: Int = 1000) -> [URL] {
        var found: [URL] = []
        for url in urls {
            if of(url) != nil || isApples(url) {
                found.append(url)
                continue
            }
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  let inside = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentTypeKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var own: [URL] = []
            for case let file as URL in inside where of(file) != nil {
                own.append(file)
                if own.count >= most { break }
            }
            found += own.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
        return Array(found.prefix(most))
    }
}

/// How the finished files are saved.
struct SavingOptions: Codable, Equatable {
    enum PhotoFormat: String, Codable, CaseIterable { case same, jpeg, png, heic }

    var photoFormat = PhotoFormat.same
    /// In percent.
    var photoQuality = 92.0
    /// Smaller files instead of the same quality.
    var savesSpace = false
    /// Where and with what a photo or a video was taken does not go into the copy.
    var removesInfo = true
    /// Every page of a PDF becomes a picture: nobody can take the mark off or copy the text.
    var locksPages = false
}

enum WorkFailure: Error {
    /// macOS cannot read it.
    case unreadable
    /// It is locked with a password.
    case locked
    /// It could not be written.
    case unwritable
}
