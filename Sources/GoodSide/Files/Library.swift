// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import Combine

/// The files in the window, and everything that is done with them before they are saved.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var files: [FileItem] = []
    @Published var chosen: FileItem.ID? { didSet { if chosen != oldValue { chosenArea = nil; look() } } }
    @Published var chosenArea: Area.ID?
    /// What a new cover looks like when it is drawn with the mouse.
    @Published var shape = CoverShape.oval
    /// What is done with the files. Until the user says otherwise, an empty page is ready for what it is there for.
    @Published private(set) var deeds: Set<Deed> = [.blur] { didSet { if deeds.contains(.blur) != oldValue.contains(.blur) { DispatchQueue.main.async { [weak self] in self?.look() } } } }
    private var hasChosen = false
    /// The pieces of the videos that were offered for a GIF, and not chosen by the user.
    private var offered: [FileItem.ID: Cut] = [:]

    /// The button that shows a file as it was is being held.
    @Published var showsOriginal = false

    /// Another picture for the watermark has another number.
    @Published private(set) var logoNumber = 0

    let settings: Settings
    let notices: Notices
    let undo = UndoManager()

    /// While files are being saved, they are looked through there.
    var isSaving = false
    private var searching: (file: FileItem.ID, wish: Searcher.Wish, task: Task<Void, Never>)?
    private var following: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []

    init(settings: Settings, notices: Notices) {
        self.settings = settings
        self.notices = notices
        // Values arrive before they are stored, so the reaction waits for the next turn of the run loop.
        settings.$parts.dropFirst().removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.look() } }.store(in: &subscriptions)
    }

    var file: FileItem? { files.first { $0.id == chosen } }

    // MARK: What is done

    func does(_ deed: Deed) -> Bool { deeds.contains(deed) }

    func set(_ deed: Deed, _ isOn: Bool) {
        hasChosen = true
        guard isOn != deeds.contains(deed) else { return }
        if isOn { deeds.insert(deed) } else { deeds.remove(deed) }
        guard deed == .gif else { return }
        if isOn { if let file { offerPiece(of: file) } } else {
            // What was only offered goes with the GIF.
            for file in files where file.choice.cut != nil && file.choice.cut == offered[file.id] { file.choice.cut = nil }
            offered = [:]
        }
    }

    /// A page about the work is open.
    func begin(with page: Page) {
        guard let deed = page.deed else { return }
        if files.isEmpty, !hasChosen { deeds = [deed] }
        if deed == .gif, does(.gif), let file { offerPiece(of: file) }
    }

    /// A whole film is no GIF: a few seconds from where the video stands are offered first.
    private func offerPiece(of file: FileItem) {
        guard file.kind == .video, file.phase == .ready, file.choice.cut == nil, file.length > GIFPlan.usual * 1.6 else { return }
        let start = min(file.position, file.length - GIFPlan.usual)
        file.choice.cut = Cut.of(start, start + GIFPlan.usual, in: file.length)
        offered[file.id] = file.choice.cut
    }

    /// The part of a video that is used, chosen for a GIF or for a new version. The usual one is all of it.
    /// What is too long for a GIF gets shorter at its other end: the end that is being moved goes where it has to.
    func cut(_ file: FileItem, _ start: Double, _ end: Double, _ deed: Deed) {
        set(deed, true)
        var start = start, end = end
        if does(.gif), end - start > GIFPlan.longest { if start != file.choice.cut?.start ?? 0 { end = start + GIFPlan.longest } else { start = end - GIFPlan.longest } }
        file.choice.cut = Cut.of(start, end, in: file.length)
        offered[file.id] = nil
    }

    /// It begins or ends where the video stands. When that is not inside of it, it moves there with the length it had.
    func cut(_ file: FileItem, from isStart: Bool, _ deed: Deed) {
        remember(file)
        set(deed, true)
        let now = file.position, old = file.choice.cut, start = old?.start ?? 0, end = old?.end ?? file.length, length = old?.length ?? GIFPlan.usual
        if isStart { cut(file, now, now < end - Cut.least ? end : min(file.length, now + length), deed) } else { cut(file, now > start + Cut.least ? start : max(0, now - length), now, deed) }
    }

    func useAll(of file: FileItem) {
        remember(file)
        offered[file.id] = nil
        guard does(.gif), file.length > GIFPlan.longest else { return file.choice.cut = nil }
        // As much as a GIF can hold.
        let start = min(file.choice.cut?.start ?? 0, file.length - GIFPlan.longest)
        file.choice.cut = Cut.of(start, start + GIFPlan.longest, in: file.length)
        notices.show(L("A GIF holds %@ at most: this is all that fits", Fmt.seconds(GIFPlan.longest)))
    }

    // MARK: The list

    func add(_ urls: [URL]) {
        let known = Set(files.map(\.url)), found = FileKind.gather(urls).filter { !known.contains($0) }
        if found.contains(where: FileKind.isApples) {
            notices.show(L("Pages, Numbers and Keynote keep their files closed. In their File menu choose Export To, PDF, and drop the PDF here."), isTrouble: true)
        } else if found.isEmpty, !urls.isEmpty, !urls.contains(where: known.contains) {
            notices.show(L("I cannot open that. Photos, videos, PDFs and documents, please"), isTrouble: true)
        }
        let new = found.compactMap { url in FileKind.of(url).map { FileItem(url, $0) } }
        guard let first = new.first else {
            if let old = files.first(where: { urls.contains($0.url) }) { chosen = old.id }
            return
        }
        files += new
        chosen = first.id
        Task {
            for file in new {
                await file.open()
                if file.phase == .broken, file.id == chosen { notices.show(L("macOS cannot open %@", file.name), isTrouble: true) }
                if does(.gif) { offerPiece(of: file) }
                look()
            }
        }
    }

    /// Other files instead of all these, opened and ready to be saved.
    func replace(_ urls: [URL], _ deeds: Set<Deed>) async -> [FileItem] {
        isSaving = true
        removeAll()
        let new = FileKind.gather(urls).compactMap { url in FileKind.of(url).map { FileItem(url, $0) } }
        self.deeds = deeds
        files = new
        for file in new {
            await file.open()
            if deeds.contains(.gif) { offerPiece(of: file) }
        }
        isSaving = false
        if !new.contains(where: { $0.phase == .ready }) { notices.show(L("I cannot open that. Photos, videos, PDFs and documents, please"), isTrouble: true) }
        return new
    }

    func remove(_ file: FileItem) {
        guard let place = files.firstIndex(where: { $0.id == file.id }), !file.isBusy else { return }
        if searching?.file == file.id { stopSearching() }
        files.remove(at: place)
        undo.removeAllActions(withTarget: file)
        if chosen == file.id { chosen = files.indices.contains(place) ? files[place].id : files.last?.id }
    }

    func removeAll() {
        stopSearching()
        following?.cancel()
        files = files.filter(\.isBusy)
        Shown.forget()
        undo.removeAllActions()
        chosen = files.first?.id
    }

    /// The next file, or the one before.
    func step(_ count: Int) {
        guard let place = files.firstIndex(where: { $0.id == chosen }), files.indices.contains(place + count) else { return }
        chosen = files[place + count].id
    }

    // MARK: Taking back

    /// Before a change: this is what "Undo" comes back to.
    func remember(_ file: FileItem) {
        let old = file.choice
        undo.registerUndo(withTarget: file) { [weak self] file in
            MainActor.assumeIsolated {
                self?.remember(file)
                file.choice = old
                file.saving = .none
                self?.chosen = file.id
            }
        }
        if !file.isBusy { file.saving = .none }
    }

    // MARK: Own areas

    func addArea(_ shape: CoverShape, _ spot: Spot? = nil) {
        guard let file, file.kind.canBeCovered, file.phase == .ready else { return }
        remember(file)
        // A round cover is round on the picture too, whatever its sides are.
        let side = 0.28 * min(file.size.width, file.size.height)
        var area = Area(shape: shape, spot: spot ?? (shape == .whole ? .whole : Spot(x: 0.5, y: 0.5, width: side / file.size.width, height: side / file.size.height)))
        // On a page it stays on this page. In a video it is there from the beginning to the end, until the user says otherwise.
        if file.hasPages {
            area.start = file.position
            area.end = file.position
        }
        area.moments[0].time = file.position
        file.choice.areas.append(area)
        chosenArea = area.id
        set(.blur, true)
    }

    func change(_ id: Area.ID, in file: FileItem, _ change: (inout Area) -> Void) {
        guard let place = file.choice.areas.firstIndex(where: { $0.id == id }) else { return }
        change(&file.choice.areas[place])
    }

    func removeArea(_ id: Area.ID) {
        guard let file, file.choice.areas.contains(where: { $0.id == id }) else { return }
        remember(file)
        file.choice.areas.removeAll { $0.id == id }
        if chosenArea == id { chosenArea = nil }
    }

    /// Something found becomes an area of the user's own: then it can be moved and changed.
    func adopt(_ track: Track, in file: FileItem) {
        remember(file)
        let room = track.part.room * settings.cover.size / 100
        var area = Area(shape: track.part.shape, spot: track.moments[0].spot)
        area.moments = track.moments.map { Moment(time: $0.time, spot: $0.spot.scaled(room, room)) }
        if file.time != nil || file.hasPages { (area.start, area.end) = (track.start, track.end) }
        file.choice.spared.insert(track.id)
        file.choice.areas.append(area)
        chosenArea = area.id
    }

    func spare(_ track: Track, _ isSpared: Bool, in file: FileItem) {
        remember(file)
        if isSpared { file.choice.spared.insert(track.id) } else { file.choice.spared.remove(track.id) }
    }

    // MARK: Following

    func follow(_ id: Area.ID) {
        guard let file, let video = file.video, following == nil, let area = file.choice.areas.first(where: { $0.id == id }), let spot = area.moments.spot(at: file.position) else { return }
        remember(file)
        let time = file.position, start = area.start ?? 0, end = area.end ?? video.length
        file.following = 0
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Following")
        following = Task {
            defer {
                following = nil
                file.following = nil
                ProcessInfo.processInfo.endActivity(activity)
            }
            do {
                let path = try await Self.work { try Follower(file: video).follow(spot, at: time, from: min(start, time), to: max(end, time)) { share in Task { @MainActor in if file.following != nil { file.following = share } } } }
                change(id, in: file) { $0.take(path.moments) }
                // From the place where it was lost the user can put the cover back and go on.
                if let lost = path.lostAfter ?? path.lostBefore {
                    file.position = lost
                    notices.show(L("I lost it at %@. Put the cover back in its place there and press Follow once more.", Fmt.clock(lost)), isTrouble: true)
                } else {
                    notices.show(L("Done: the cover goes along"))
                }
            } catch {
                if !(error is CancellationError) { notices.show(L("I could not follow it"), isTrouble: true) }
            }
        }
    }

    func stopFollowing() { following?.cancel() }

    /// Long work away from the main thread, which stops when its task is cancelled.
    nonisolated static func work<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        let task = Task.detached(priority: .userInitiated) { try body() }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    // MARK: Searching

    /// Nothing has been looked for in this file yet, or not everything that is wanted now.
    func needsSearch(_ file: FileItem) -> Bool {
        guard file.phase == .ready, file.kind.canBeCovered, !settings.parts.isEmpty else { return false }
        switch file.search {
        case .none: return true
        case .done, .failed: return !file.searched.holds(Searcher.Wish(settings.parts))
        case .running: return false
        }
    }

    /// Somebody in it could not be made out, and it matters.
    func isUnsure(_ file: FileItem) -> Bool {
        // Whoever is covered along the outline cannot be missed.
        let wanted = settings.parts.contains(.torso) ? settings.parts.subtracting(BodyPart.inner) : settings.parts
        return does(.blur) && file.search == .done && !file.missed.isDisjoint(with: wanted)
    }

    /// Why the user has to look at this file. Nil: everything is well.
    func doubt(about file: FileItem) -> String? {
        if isUnsure(file) { return L("Somebody is here whom I cannot make out. Cover by hand what I have missed") }
        return keepsGround(file) ? L("I see nobody in front here, so there is nothing to put a background behind.") : nil
    }

    /// Nobody stands in front in this photo, so there is nothing to put a new background behind.
    func keepsGround(_ file: FileItem) -> Bool { does(.ground) && file.kind == .photo && file.hasFront == false && settings.backdrop.kind != .fog }

    /// Looks into the chosen file first. Photos and pages are looked through ahead, a video only when it is its turn.
    func look() {
        if let now = searching {
            // The file that is open comes first, and whoever wants more now does not wait for the end.
            if file.map({ $0.id != now.file && needsSearch($0) }) ?? false || !now.wish.holds(Searcher.Wish(settings.parts)) { stopSearching() }
            return
        }
        guard does(.blur), !isSaving, let next = file.flatMap({ needsSearch($0) ? $0 : nil }) ?? files.first(where: { $0.kind != .video && needsSearch($0) }) else { return }
        let task = Task {
            await search(next)
            searching = nil
            look()
        }
        searching = (next.id, next.searched.and(Searcher.Wish(settings.parts)), task)
    }

    func stopSearching() {
        searching?.task.cancel()
    }

    /// Looks through one file and shows what was found while it goes on.
    func search(_ file: FileItem) async {
        let wish = file.searched.and(Searcher.Wish(settings.parts)), builder = TrackBuilder(length: file.time), isFirst = file.tracks.isEmpty, searcher = Searcher(wish: wish)
        // A window that is not seen must not make it slower.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Looking through a file")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        file.search = .running(0)
        do {
            var frames: [SeenFrame] = []
            switch file.kind {
            case .photo:
                guard let picture = await file.picture() else { throw WorkFailure.unreadable }
                frames = [try await Self.work { try searcher.look(at: CIImage(cgImage: picture)) }]
            case .video:
                guard let video = file.video else { throw WorkFailure.unreadable }
                frames = try await Self.work {
                    var seen: [SeenFrame] = [], told = Date.distantPast, shown = Date()
                    return try searcher.look(through: video) { share, frame in
                        seen.append(frame)
                        guard told.timeIntervalSinceNow < -0.1 else { return }
                        told = Date()
                        // The first covers appear while the search goes on.
                        let tracks = isFirst && shown.timeIntervalSinceNow < -0.6 ? builder.tracks(seen) : nil
                        if tracks != nil { shown = Date() }
                        Task { @MainActor in
                            guard case .running = file.search else { return }
                            file.search = .running(share)
                            if let tracks { file.show(tracks) }
                        }
                    }
                }
            case .pdf:
                guard let pdf = file.pdf else { throw WorkFailure.unreadable }
                for number in 0..<pdf.pages {
                    frames.append(try await Self.work { try pdf.look(at: number, with: searcher) })
                    file.search = .running(Double(number + 1) / Double(pdf.pages))
                }
            case .office, .text: break
            }
            file.searched = wish
            file.take(frames, builder)
            file.search = .done
            await showFaces(file)
        } catch is CancellationError {
            file.search = .none
        } catch {
            file.searched = wish
            file.search = .failed
            journal(J("The search failed: %1$@: %2$@", file.name, String(describing: error)))
        }
    }

    /// Small pictures of what was found, for the row on the side. Of a page full of words the first lines are enough.
    private func showFaces(_ file: FileItem) async {
        let photo = file.kind == .photo ? await file.picture() : nil
        for track in file.tracks.prefix(60) where file.faces[track.id] == nil {
            let best = track.best
            var image: CGImage?
            switch file.kind {
            case .photo: image = photo
            case .video: image = try? await file.video?.picture(at: best.time, side: 720)
            case .pdf: image = file.pdf?.picture(of: Int(best.time), scale: 1)
            case .office, .text: break
            }
            guard let image, file.tracks.contains(track) else { continue }
            let width = Double(image.width), height = Double(image.height), across = best.spot.width * width, down = best.spot.height * height
            // Of a line of a text its first letters are seen.
            let isText = track.part == .text && across > down, side = (isText ? down : max(across, down)) * 1.25, shift = isText ? (down - across) / 2 : 0, turn = best.spot.turn * .pi / 180
            let place = CGRect(x: best.spot.x * width + shift * cos(turn) - side / 2, y: best.spot.y * height + shift * sin(turn) - side / 2, width: side, height: side).integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
            guard let part = Picture.piece(place, of: image, side: 2 * Metrics.found) else { continue }
            let share = Metrics.found / CGFloat(max(part.width, part.height))
            file.showFace(NSImage(cgImage: part, size: NSSize(width: CGFloat(part.width) * share, height: CGFloat(part.height) * share)), of: track.id)
        }
    }

    // MARK: What is seen and saved

    /// The picture for the watermark.
    func takeLogo(_ url: URL) {
        do {
            try Logo.take(url)
            logoNumber += 1
            settings.mark.usesPicture = true
        } catch {
            notices.show(L("macOS cannot open %@", url.lastPathComponent), isTrouble: true)
        }
    }

    func removeLogo() {
        Logo.remove()
        logoNumber += 1
    }

    /// There is something to write on the files.
    var hasMark: Bool { settings.mark.usesPicture ? Logo.image != nil : !settings.mark.words.isEmpty }

    func veil(for file: FileItem) -> Veil {
        guard does(.blur), file.kind.canBeCovered else { return Veil() }
        return Veil(style: settings.cover, parts: settings.parts, tracks: file.tracks, spared: file.choice.spared, areas: file.choice.areas)
    }

    /// Which part of the picture stays and which way round it is.
    func framing(of file: FileItem) -> Framing {
        guard does(.remix), Deed.remix.suits(file.kind) else { return Framing() }
        var framing = settings.remix.framing
        (framing.x, framing.y) = (file.choice.middle.x, file.choice.middle.y)
        return framing
    }

    /// Whether the user's own background is chosen and can be read.
    var lacksGround: Bool { does(.ground) && Backdrops.stand(settings.backdrop).isMissing }

    /// How a video is played, so that it looks as its copy will.
    func reel(for file: FileItem) -> Reel {
        let isGIF = does(.gif), hasRemix = does(.remix)
        var reel = Reel(cut: isGIF || hasRemix ? file.choice.cut : nil, isRound: isGIF || (hasRemix && file.choice.cut != nil))
        if hasRemix { (reel.speed, reel.isSilent) = (settings.remix.speed / 100, settings.remix.isSilent) }
        if isGIF { (reel.way, reel.speed, reel.isSilent, reel.rate) = (settings.gif.way, reel.speed * settings.gif.speed / 100, true, Double(settings.gif.rate)) }
        return reel
    }

    func recipe(for file: FileItem) -> Recipe {
        func suits(_ deed: Deed) -> Bool { does(deed) && deed.suits(file.kind) }
        var recipe = Recipe(veil: veil(for: file), options: settings.options)
        if suits(.ground) { recipe.stand = Backdrops.stand(settings.backdrop) }
        if suits(.remix) {
            recipe.remix = settings.remix
            recipe.remix?.framing = framing(of: file)
        }
        if does(.mark) {
            let painter = MarkPainter(mark: settings.mark, logo: Logo.image, isDark: Picture.needsDarkMark(file.light))
            recipe.painter = painter.isEmpty ? nil : painter
        }
        if suits(.gif) { recipe.gif = settings.gif }
        if file.kind == .video, recipe.remix != nil || recipe.gif != nil { recipe.cut = file.choice.cut }
        return recipe
    }

    /// What is seen in the window: the copy, or for a moment the file as it was. Its frame stays, or everything would jump.
    func preview(of file: FileItem) -> Recipe { showsOriginal ? recipe(for: file).original : recipe(for: file) }
}

/// The picture used as a watermark. Good Side keeps a copy of its own.
@MainActor
enum Logo {
    private static var loaded: CGImage?

    static var image: CGImage? {
        if loaded == nil, let source = CGImageSourceCreateWithURL(AppPaths.logo as CFURL, nil) { loaded = CGImageSourceCreateImageAtIndex(source, 0, nil) }
        return loaded
    }

    /// Not larger than needed: the mark is never as large as a whole photo.
    static func take(_ url: URL) throws {
        guard let image = (try? PhotoFile(url))?.picture.flatMap({ Picture.drawn(Picture.reduced($0, to: 1600)) }) ?? drawing(url) else { throw WorkFailure.unreadable }
        try FileManager.default.createDirectory(at: AppPaths.logo.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw WorkFailure.unwritable }
        try data.write(to: AppPaths.logo, options: .atomic)
        loaded = image
    }

    /// SVG and PDF are drawings: they are as large as one wants them.
    private static func drawing(_ url: URL) -> CGImage? {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else { return nil }
        let share = 1600 / max(image.size.width, image.size.height)
        var place = CGRect(x: 0, y: 0, width: (image.size.width * share).rounded(), height: (image.size.height * share).rounded())
        return image.cgImage(forProposedRect: &place, context: nil, hints: nil)
    }

    static func remove() {
        loaded = nil
        try? FileManager.default.removeItem(at: AppPaths.logo)
    }

    /// The tests begin from the beginning.
    static func forget() { loaded = nil }
}
