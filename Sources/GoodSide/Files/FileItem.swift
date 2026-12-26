// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import CoreImage
import QuickLookThumbnailing

/// One opened file and everything that is known and decided about it.
@MainActor
final class FileItem: ObservableObject, Identifiable {
    enum Phase: Equatable { case opening, ready, broken }
    enum Search: Equatable { case none, running(Double), done, failed }
    enum Saving: Equatable {
        case none, waiting, running(Double), done(URL)
        /// There was nothing to cover and nothing to write on it.
        case skipped
        case failed(String)
    }

    /// What the user can take back.
    struct Choice: Equatable {
        var areas: [Area] = []
        /// What was found but stays as it is.
        var spared: Set<Int> = []
        /// The part of a video that goes into the copy. Nil: all of it.
        var cut: Cut?
        /// The middle of what stays when the shape changes, in shares of the picture.
        var middle = CGPoint(x: 0.5, y: 0.5)
    }

    let id = UUID()
    let url: URL
    let kind: FileKind

    @Published private(set) var phase = Phase.opening
    /// Upright: pixels of a photo or a video, points of a page.
    @Published private(set) var size = CGSize.zero
    /// Seconds of a video, or the number of pages.
    @Published private(set) var length = 0.0
    @Published private(set) var thumbnail: NSImage?
    /// The moment of the video or the page that is shown.
    @Published var position = 0.0
    @Published var choice = Choice()
    @Published private(set) var tracks: [Track] = []
    /// A small picture of everything found.
    @Published private(set) var faces: [Int: NSImage] = [:]
    /// Small pictures of a video from its beginning to its end.
    @Published private(set) var strip: [CGImage] = []
    /// Whether anything stands in front of the background of a photo. Nil: nobody has asked yet.
    @Published var hasFront: Bool?
    @Published var search = Search.none
    @Published var saving = Saving.none
    /// The share of the way while something is being followed.
    @Published var following: Double?

    private(set) var video: VideoFile?
    private(set) var pdf: PDFFile?
    /// How light the picture is, for the color of the mark.
    private(set) var light = 1.0
    private(set) var frames: [SeenFrame] = []
    /// What somebody in it has, but where, could not be made out: the user has to look too.
    private(set) var missed: Set<BodyPart> = []
    /// What has been looked for already.
    var searched = Searcher.Wish()

    /// The preview of a photo is not larger than this.
    nonisolated static let shown: CGFloat = 2600

    init(_ url: URL, _ kind: FileKind) {
        self.url = url
        self.kind = kind
    }

    var name: String { url.lastPathComponent }
    var isBusy: Bool { if case .running = saving { return true } else { return saving == .waiting } }
    var hasPages: Bool { kind == .pdf && length > 1 }
    /// Nil: every picture stands for itself.
    var time: Double? { kind == .video ? length : nil }

    // MARK: Opening

    func open() async {
        guard phase == .opening else { return }
        do {
            switch kind {
            case .photo, .office, .text:
                let read = try await Self.read(url, kind)
                size = read.size
                take(read.image)
                Shown.keep(read.image, of: id)
            case .video:
                let video = try await VideoFile(url)
                take(try await video.picture(at: min(1, video.length / 3), side: 900))
                self.video = video
                size = video.size
                length = video.length
            case .pdf:
                let pdf = try PDFFile(url)
                self.pdf = pdf
                size = pdf.size(of: 0)
                length = Double(pdf.pages)
                if let first = pdf.picture(of: 0, scale: 900 / max(size.width, size.height, 1)) { take(first) }
            }
            phase = .ready
        } catch {
            phase = .broken
            journal(J("Could not be opened: %1$@: %2$@", name, String(describing: error)))
        }
    }

    /// A photo, or the first page of a document: not larger than it is shown. "size" is that of the file itself.
    private nonisolated static func read(_ url: URL, _ kind: FileKind) async throws -> (image: CGImage, size: CGSize) {
        switch kind {
        case .photo:
            return try await Library.work {
                let file = try PhotoFile(url)
                guard let image = file.picture.flatMap({ Picture.drawn(Picture.reduced($0, to: shown)) }) else { throw WorkFailure.unreadable }
                return (image, file.size)
            }
        case .text:
            return try await Library.work {
                let file = try TextFile(url)
                guard let image = file.picture(scale: 2) else { throw WorkFailure.unreadable }
                return (image, file.paper)
            }
        default:
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 1400, height: 1400), scale: 1, representationTypes: .thumbnail)
            let image = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
            return (image, CGSize(width: image.width, height: image.height))
        }
    }

    /// The picture of a photo or a document. It is read once more if others have taken its place in the memory.
    func picture() async -> CGImage? {
        if let kept = Shown.picture(of: id) { return kept }
        guard let image = try? await Self.read(url, kind).image else { return nil }
        Shown.keep(image, of: id)
        return image
    }

    /// They are made only when somebody wants to see them.
    func showStrip() async {
        guard let video, strip.isEmpty else { return }
        let count = 14
        var pictures: [CGImage] = []
        for number in 0..<count {
            guard !Task.isCancelled, let picture = try? await video.picture(at: (Double(number) + 0.5) / Double(count) * length, side: 120) else { break }
            pictures.append(picture)
        }
        if pictures.count == count { strip = pictures }
    }

    private func take(_ image: CGImage) {
        light = Picture.light(image)
        let side: CGFloat = 168, share = min(1, side / CGFloat(max(image.width, image.height)))
        if let small = Picture.drawn(Picture.reduced(CIImage(cgImage: image), to: side)) {
            thumbnail = NSImage(cgImage: small, size: NSSize(width: CGFloat(image.width) * share / 2, height: CGFloat(image.height) * share / 2))
        }
    }

    // MARK: What was found

    func take(_ frames: [SeenFrame], _ builder: TrackBuilder) {
        self.frames = frames
        missed = Self.missed(frames, isVideo: kind == .video)
        show(builder.tracks(frames))
    }

    /// In a video a single blurred frame says nothing: it has to be so for half a second.
    static func missed(_ frames: [SeenFrame], isVideo: Bool) -> Set<BodyPart> {
        guard isVideo else { return frames.reduce(into: []) { $0.formUnion($1.missed) } }
        var missed: Set<BodyPart> = [], since: [BodyPart: Double] = [:]
        for frame in frames {
            since = since.filter { frame.missed.contains($0.key) }
            for part in frame.missed {
                let start = since[part] ?? frame.time
                since[part] = start
                if frame.time - start >= 0.5 { missed.insert(part) }
            }
        }
        return missed
    }

    /// What was spared stays spared when it is found again.
    func show(_ new: [Track]) {
        let old = tracks
        guard new != old else { return }
        let spared = old.filter { choice.spared.contains($0.id) }
        tracks = new
        choice.spared = Set(new.filter { track in
            spared.contains { $0.part == track.part && ($0.spot(at: track.best.time)?.shares(with: track.best.spot) ?? 0) > 0.4 }
        }.map(\.id))
        faces = [:]
    }

    func showFace(_ image: NSImage, of track: Int) { faces[track] = image }
}

/// The pictures that were needed last. Only a few are kept: those of a few hundred photos would fill the memory of the Mac.
@MainActor
enum Shown {
    private static let most = 4
    private static var kept: [(id: UUID, image: CGImage)] = []

    static func picture(of id: UUID) -> CGImage? {
        guard let place = kept.firstIndex(where: { $0.id == id }) else { return nil }
        let found = kept.remove(at: place)
        kept.append(found)
        return found.image
    }

    static func keep(_ image: CGImage, of id: UUID) {
        kept.removeAll { $0.id == id }
        kept.append((id, image))
        if kept.count > most { kept.removeFirst() }
    }

    static func forget() { kept = [] }
}
