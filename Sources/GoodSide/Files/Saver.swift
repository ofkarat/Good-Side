// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// Makes the finished copies. The originals are never touched.
@MainActor
final class Saver: ObservableObject {
    /// What is being saved now, and the share of the way.
    @Published private(set) var progress: Double?
    /// The copies made last, the newest first.
    @Published private(set) var results: [URL] = []

    /// Everything is done: what has come of it, and whether it is good. Not called when the user has stopped it.
    var onFinish: ((String, Bool) -> Void)?

    let library: Library
    private var settings: Settings { library.settings }
    private var task: Task<Void, Never>?

    init(library: Library) { self.library = library }

    var isBusy: Bool { task != nil }

    func stop() { task?.cancel() }

    /// Leaves out what is broken. The answer comes with a notice.
    func save(_ files: [FileItem]) {
        let files = files.filter { $0.phase == .ready && !$0.isBusy }
        guard task == nil, !files.isEmpty else { return }
        guard !library.deeds.isEmpty else { return library.notices.show(L("Nothing is switched on. Open a section on the left and switch it on"), isTrouble: true) }
        guard isReady, let folder = target() else { return }
        run(files, to: folder.url)
    }

    /// Nothing is missing for what is switched on. If something is, the user reads what.
    private var isReady: Bool {
        if library.lacksGround {
            library.notices.show(L("Choose your own photo or video for the background first"), isTrouble: true)
            return false
        }
        if library.does(.mark), !library.hasMark {
            library.notices.show(L("The watermark is empty: write something or choose a picture"), isTrouble: true)
            return false
        }
        return true
    }

    /// Where the copies go; "url" is nil when they go next to the originals. Nil: the user has thought better of it.
    private func target() -> (url: URL?, Void)? {
        switch settings.place {
        case .beside: return (nil, ())
        case .folder:
            guard let folder = settings.folder.flatMap({ FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }) ?? Self.choose() else { return nil }
            settings.folder = folder
            return (folder, ())
        case .ask: return Self.choose().map { ($0, ()) }
        }
    }

    static func choose() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L("Open")
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// The frame where a video stands becomes a photo, with everything that is done with the video.
    func saveFrame(of file: FileItem) {
        guard task == nil, file.phase == .ready, !file.isBusy, let video = file.video, isReady, let folder = target() else { return }
        var recipe = library.recipe(for: file)
        (recipe.gif, recipe.cut) = (nil, nil)
        let time = min(file.position, max(0, file.length - 0.02)), place = folder.url ?? file.url.deletingLastPathComponent(), name = file.url.deletingPathExtension().lastPathComponent + Self.clean(settings.ending)
        // The video may not have been looked through yet: this one frame has to be.
        let isKnown = file.search == .done && !library.needsSearch(file), wish = library.does(.blur) && !settings.parts.isEmpty && !isKnown ? Searcher.Wish(settings.parts) : nil
        library.isSaving = true
        library.stopSearching()
        progress = 0
        results = []
        task = Task { [recipe] in
            do {
                let copy = try await video.saveFrame(at: time, recipe, wish) { ending in Self.free(place, name, ending) }
                results = [copy]
                library.notices.show(L("Saved: %ld. The originals are as they were", 1))
                journal(J("Saved: %@", copy.lastPathComponent))
                if settings.playsSounds { Sounds.play() }
            } catch {
                if !(error is CancellationError) {
                    library.notices.show(L("Not saved: %1$ld. %2$@", 1, Self.reason(error)), isTrouble: true)
                    journal(J("Not saved: %1$@: %2$@", file.name, String(describing: error)))
                }
            }
            (task, progress) = (nil, nil)
            library.isSaving = false
            if settings.showsResult, !results.isEmpty, !DryRun.isOn { NSWorkspace.shared.activateFileViewerSelecting(results) }
            library.look()
        }
    }

    private func run(_ files: [FileItem], to folder: URL?) {
        library.isSaving = true
        library.stopSearching()
        files.forEach { $0.saving = .waiting }
        progress = 0
        results = []
        // The Mac does not fall asleep on the way, and a window that is not seen does not make it slower.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Saving copies")
        task = Task {
            defer { ProcessInfo.processInfo.endActivity(activity) }
            // Videos keep the whole Mac busy by themselves; everything else goes along with them.
            async let videos: Void = work(files.filter { $0.kind == .video }, files, folder)
            async let others: Void = work(files.filter { $0.kind != .video }, files, folder)
            _ = await (videos, others)
            finish(files)
        }
    }

    private func work(_ some: [FileItem], _ all: [FileItem], _ folder: URL?) async {
        for file in some {
            guard !Task.isCancelled else {
                file.saving = .none
                continue
            }
            do {
                if let result = try await save(file, to: folder, progress: { share in
                    file.saving = .running(share)
                    self.count(all)
                }) {
                    file.saving = .done(result)
                    results.insert(result, at: 0)
                    journal(J("Saved: %@", result.lastPathComponent))
                } else {
                    file.saving = .skipped
                }
            } catch {
                file.saving = error is CancellationError ? .none : .failed(Self.reason(error))
                if !(error is CancellationError) { journal(J("Not saved: %1$@: %2$@", file.name, String(describing: error))) }
            }
            count(all)
        }
    }

    private func count(_ all: [FileItem]) {
        let done = all.reduce(0.0) { sum, file in
            switch file.saving {
            case .waiting: return sum
            case .running(let share): return sum + share
            default: return sum + 1
            }
        }
        progress = done / Double(max(all.count, 1))
    }

    private func finish(_ files: [FileItem]) {
        let wasStopped = Task.isCancelled
        task = nil
        progress = nil
        library.isSaving = false
        let failed = files.filter { if case .failed = $0.saving { return true } else { return false } }, skipped = files.filter { $0.saving == .skipped }
        let unsure = files.filter { if case .done = $0.saving { return library.doubt(about: $0) != nil } else { return false } }
        if wasStopped {
            library.notices.show(L("Stopped. Finished copies stay"))
        } else {
            let text: String
            if let first = failed.first, case .failed(let reason) = first.saving {
                text = L("Not saved: %1$ld. %2$@", failed.count, reason)
            } else if !unsure.isEmpty {
                text = L("Saved: %1$ld. Files I am not sure about: %2$ld, look at them yourself", results.count, skipped.count + unsure.count)
            } else if !skipped.isEmpty {
                text = L("Saved: %1$ld. Nothing to do: %2$ld, look at them yourself", results.count, skipped.count)
            } else {
                text = L("Saved: %ld. The originals are as they were", results.count)
            }
            let isGood = failed.isEmpty && skipped.isEmpty && unsure.isEmpty
            library.notices.show(text, isTrouble: !isGood)
            onFinish?(text, isGood)
        }
        if settings.showsResult, !results.isEmpty, !DryRun.isOn { NSWorkspace.shared.activateFileViewerSelecting(results) }
        library.look()
    }

    static func reason(_ error: Error) -> String {
        switch error as? WorkFailure {
        case .unreadable: return L("macOS cannot read the file")
        case .locked: return L("The file is locked with a password")
        case .unwritable: return L("macOS cannot write there")
        case nil: return error is Zip.Failure || error is OfficeFile.Failure ? L("macOS cannot read the file") : error.localizedDescription
        }
    }

    // MARK: One file

    /// Nil: there was nothing to do with it.
    func save(_ file: FileItem, to folder: URL?, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws -> URL? {
        progress(0)
        let looks = library.does(.blur) && !settings.parts.isEmpty && file.kind.canBeCovered
        if looks, file.search != .done || library.needsSearch(file) {
            await library.search(file)
            try Task.checkCancellation()
            // Something may be seen that should not be: better no copy than such a one.
            guard file.search == .done else { throw WorkFailure.unreadable }
        }
        let url = file.url, kind = file.kind, report: @Sendable (Double) -> Void = { share in Task { @MainActor in if case .running = file.saving { progress(share) } } }
        var recipe = library.recipe(for: file)
        // The share of the way that looking through a photo takes. A video has been looked through already.
        let ahead = looks && kind == .photo ? 0.8 : 0
        if ahead > 0 {
            let first = recipe, wish = Searcher.Wish(settings.parts)
            recipe.veil = try await Library.work { try Self.veil(first, url, wish) { report($0 * ahead) } }
        }
        guard !recipe.isEmpty else { return nil }
        let fm = FileManager.default, place = folder ?? url.deletingLastPathComponent()
        // Half a file never appears next to the original: it comes there finished.
        let stage = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: place, create: true)
        defer { try? fm.removeItem(at: stage) }

        let ending: String, draft = stage.appendingPathComponent("copy"), wishes = recipe
        switch kind {
        case .photo:
            let hasFront: Bool
            (ending, hasFront) = try await Library.work {
                let photo = try PhotoFile(url), type = photo.target(wishes)
                let hasFront = try photo.save(to: draft, as: type, wishes) { report(ahead + $0 * (1 - ahead)) }
                return (type == photo.type && !url.pathExtension.isEmpty ? url.pathExtension : type == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "jpg", hasFront)
            }
            if wishes.stand != nil { file.hasFront = hasFront }
            // Another background was all there was to do, and there is nobody to put it behind.
            if library.keepsGround(file), wishes.isOnlyGround { return nil }
        case .video:
            guard let video = file.video else { throw WorkFailure.unreadable }
            if let plan = wishes.gif {
                ending = "gif"
                try await GIFMaker(video: video, recipe: wishes, plan: plan).save(to: draft, progress: report)
                break
            }
            let target = VideoFile.target(url)
            ending = target.ending
            try await video.save(to: draft, as: target.type, wishes, progress: report)
        case .pdf:
            ending = "pdf"
            try await Library.work { try PDFFile(url).save(to: draft, wishes, progress: report) }
        case .office:
            ending = url.pathExtension
            guard let painter = wishes.painter else { return nil }
            try await Library.work {
                var office = try OfficeFile(Data(contentsOf: url))
                try office.mark { painter.png($0) }
                try office.data.write(to: draft)
            }
        case .text:
            ending = "pdf"
            guard wishes.painter != nil else { return nil }
            try await Library.work { try TextFile(url).save(to: draft, wishes, progress: report) }
        }
        try Task.checkCancellation()
        let target = Self.free(place, url.deletingPathExtension().lastPathComponent + Self.clean(settings.ending), ending)
        try fm.moveItem(at: draft, to: target)
        return target
    }

    /// The window has shown only the first frame of a photo that moves. All the others are looked through before they are saved.
    private nonisolated static func veil(_ recipe: Recipe, _ url: URL, _ wish: Searcher.Wish, _ progress: (Double) -> Void) throws -> Veil {
        let photo = try PhotoFile(url)
        var veil = recipe.veil
        guard photo.frames(in: photo.target(recipe)) > 1 else { return veil }
        let builder = TrackBuilder(length: photo.hasPages ? nil : Double(photo.frames) * Searcher.step), spared = veil.tracks.filter { veil.spared.contains($0.id) }
        veil.tracks = builder.tracks(try Searcher(wish: wish).look(through: photo, progress: progress))
        // What was left open in the first frame stays open all the way.
        veil.spared = Set(veil.tracks.filter { track in spared.contains { $0.part == track.part && (track.spot(at: 0)?.shares(with: $0.moments[0].spot) ?? 0) > 0.4 } }.map(\.id))
        return veil
    }

    /// What cannot be a part of a name is left out.
    nonisolated static func clean(_ ending: String) -> String { String(ending.filter { !"/:\n\r\t".contains($0) }.prefix(60)) }

    /// A name nobody has yet: "photo-good", then "photo-good 2".
    nonisolated static func free(_ folder: URL, _ name: String, _ ending: String) -> URL {
        let fm = FileManager.default
        for number in 1... {
            let url = folder.appendingPathComponent(number == 1 ? name : "\(name) \(number)").appendingPathExtension(ending)
            if !fm.fileExists(atPath: url.path) { return url }
        }
        return folder.appendingPathComponent(name).appendingPathExtension(ending)
    }
}
