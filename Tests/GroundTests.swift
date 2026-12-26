// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage
import Foundation

@MainActor func groundTests() async {
    /// Half of the picture stays, the other half is background.
    func half(_ frame: CGRect) -> CIImage { CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: frame.width / 2, height: frame.height)).composited(over: CIImage(color: .black).cropped(to: frame)) }
    func stand(_ kind: Backdrop.Kind, _ change: (inout Backdrop) -> Void = { _ in }) -> Stand {
        var backdrop = Backdrop()
        backdrop.kind = kind
        change(&backdrop)
        return Stand(backdrop: backdrop)
    }
    let board = CIImage(cgImage: chessboard(400, 300))

    await test("the background goes, whoever stands in front stays") {
        for kind in Backdrop.Kind.allCases where kind != .own {
            guard let points = Picture.drawn(GroundPainter.paint(stand(kind) { $0.color = 0x0000FF }, at: 0, on: board, mask: half(board.extent))).map(Points.init) else { return expect(false, "no picture") }
            equal(points.width, 400); equal(points.height, 300)
            expect(points.roughness(0.05...0.4, 0.1...0.9) > 100, "\(kind): in front"); expect(points.roughness(0.6...0.95, 0.1...0.9) < (kind == .scene ? 80 : 45), "\(kind): behind")
            equal(points[0.9, 0.5][3], kind == .clear ? 0 : 255, "\(kind)")
            if kind == .color { expect(isLike(points[0.9, 0.5], 0, 0, 255)) }
        }
    }
    await test("however the edge is moved, whoever stands there never becomes clear") {
        let gray = CIImage(cgImage: drawn(400, 300) { $0.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 400, height: 300)) })
        for edge in [-100.0, -50, 0, 50, 100] {
            for softness in [0.0, 25, 100] {
                guard let points = Picture.drawn(GroundPainter.paint(stand(.color) { ($0.color, $0.edge, $0.softness) = (0x0000FF, edge, softness) }, at: 0, on: gray, mask: half(gray.extent))).map(Points.init) else { return expect(false, "no picture") }
                expect(isLike(points[0.25, 0.5], 128, 128, 128, 3), "\(edge) \(softness): \(points[0.25, 0.5])"); expect(isLike(points[0.8, 0.5], 0, 0, 255, 3), "\(edge) \(softness): \(points[0.8, 0.5])")
            }
        }
    }
    await test("nobody in front: only the fog has something to do") {
        for kind in Backdrop.Kind.allCases {
            let painted = GroundPainter.paint(stand(kind), at: 0, on: board, mask: nil)
            if kind == .fog { expect(Picture.drawn(painted).map(Points.init).map { $0.roughness(0.1...0.9, 0.1...0.9) < 45 } ?? false) } else { expect(painted === board, "\(kind)") }
        }
        expect(stand(.own).isMissing); expect(!stand(.scene).isMissing)
    }
    await test("every scene fills the picture from edge to edge, whatever its shape is, and the same moment looks the same") {
        for scene in Scene.allCases {
            for size in [CGSize(width: 320, height: 180), CGSize(width: 180, height: 320), CGSize(width: 201, height: 201)] {
                let painted = ScenePainter.paint(scene, size, at: 2.5)
                guard let points = Picture.drawn(painted.cropped(to: CGRect(origin: .zero, size: size))).map(Points.init), let again = Picture.drawn(ScenePainter.paint(scene, size, at: 2.5).cropped(to: CGRect(origin: .zero, size: size))).map(Points.init) else { return expect(false, "no picture") }
                equal(points.width, Int(size.width), "\(scene)"); equal(points.height, Int(size.height), "\(scene)")
                for (x, y) in [(0.01, 0.01), (0.99, 0.01), (0.01, 0.99), (0.99, 0.99), (0.5, 0.5)] { equal(points[x, y][3], 255, "\(scene) \(size)"); equal(points[x, y], again[x, y], "\(scene) \(size)") }
            }
        }
    }
    await test("a background of another shape is cut, and never leaves an empty place") {
        for size in [CGSize(width: 100, height: 700), CGSize(width: 900, height: 80), CGSize(width: 3000, height: 2000)] {
            let blue = CIImage(color: .blue).cropped(to: CGRect(x: 7, y: -3, width: size.width, height: size.height)), frame = CGRect(x: 0, y: 0, width: 320, height: 180)
            guard let points = Picture.drawn(GroundPainter.filling(blue, frame)).map(Points.init) else { return expect(false, "no picture") }
            equal(points.width, 320); equal(points.height, 180)
            for (x, y) in [(0.02, 0.02), (0.98, 0.02), (0.02, 0.98), (0.98, 0.98)] { expect(isLike(points[x, y], 0, 0, 255, 6), "\(size): \(points[x, y])") }
        }
    }
    await test("the user's own photo or video is read once, and what is gone is missing") {
        Backdrops.forget()
        let photo = try write([chessboard(120, 80)], "behind.png", .png), video = try await film("behind.mov", size: CGSize(width: 320, height: 240), count: 15, color: CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        @MainActor func own(_ url: URL) -> Stand { var backdrop = Backdrop(); (backdrop.kind, backdrop.path) = (.own, url.path); return Backdrops.stand(backdrop) }
        expect(own(photo).picture != nil && own(photo).film == nil && !own(photo).isMissing); expect(own(video).film != nil && own(video).picture == nil && !own(video).isMissing)
        expect(own(photo) == own(photo) && own(video) == own(video), "the same one every time"); expect(own(testRoot.appendingPathComponent("gone.png")).isMissing); expect(own(testRoot.appendingPathComponent("gone.mov")).isMissing)
    }
    await test("a photo with nobody in it: nothing is saved when another background was all there was to do") {
        let suite = "com.ofkarat.goodside.tests.ground", defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = Settings(defaults: defaults), desk = Desk(settings: settings), source = try write([drawn(640, 480) { $0.setFillColor(CGColor(gray: 0.6, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 640, height: 480)) }], "wall.png", .png)
        settings.backdrop.kind = .scene
        desk.library.begin(with: .ground)
        desk.library.add([source])
        expect(await until { desk.library.file?.phase == .ready })
        desk.saver.save(desk.library.files)
        expect(await until { !desk.saver.isBusy })
        equal(desk.library.file?.saving, .skipped); equal(desk.library.file?.hasFront, false); expect(desk.library.doubt(about: desk.library.files[0]) != nil)
        settings.remix.framing.isMirrored = true
        desk.library.set(.remix, true)
        desk.saver.save(desk.library.files)
        expect(await until { !desk.saver.isBusy })
        equal(desk.saver.results.map(\.lastPathComponent), ["wall-good.png"], "the mirror is something to do")
        defaults.removePersistentDomain(forName: suite)
    }
}

@MainActor func filmTests() async {
    /// Where the light square is, from 0 to 1.
    func square(_ video: VideoFile, at time: Double) async throws -> Double {
        let generator = AVAssetImageGenerator(asset: video.asset)
        (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (.zero, .zero)
        let points = Points(try await generator.image(at: CMTime(seconds: time, preferredTimescale: 60_000)).image), found = (0..<200).filter { let point = points[(Double($0) + 0.5) / 200, 0.42]; return point[0] > 180 && point[2] < 120 }
        return found.isEmpty ? -1 : Double(found.reduce(0, +)) / Double(found.count) / 200
    }

    await test("a piece of a video at twice its speed: shorter, with the sound, and from the right moment") {
        let video = try await VideoFile(try await film("piece.mov")), copy = testRoot.appendingPathComponent("piece-copy.mov")
        try await video.save(to: copy, as: .mov, Recipe(remix: Remix(speed: 200), cut: Cut(start: 0.5, end: 1.5)), progress: { _ in })
        let done = try await VideoFile(copy)
        near(done.length, 0.5, 0.05); equal(try await done.asset.loadTracks(withMediaType: .audio).count, 1, "the sound"); equal(done.size, video.size)
        // After half a second the square is a quarter of its way on.
        near(try await square(done, at: 0), 0.35, 0.06); near(try await square(done, at: 0.46), 0.64, 0.08)
    }
    await test("a new version: another shape, the other way round, and without a sound") {
        let video = try await VideoFile(try await film("other.mov")), copy = testRoot.appendingPathComponent("other-copy.mov")
        try await video.save(to: copy, as: .mov, Recipe(remix: Remix(framing: Framing(shape: .wide, margin: .black, isMirrored: true, turns: 2), isSilent: true)), progress: { _ in })
        let done = try await VideoFile(copy)
        equal(try await done.asset.loadTracks(withMediaType: .audio).count, 0); equal(done.size, CGSize(width: 640, height: 360)); near(done.length, video.length, 0.05)
        // Turned over and mirrored the square goes from the left to the right again.
        near(try await square(done, at: 0.1), try await square(video, at: 0.1), 0.05)
        try await video.save(to: copy.appendingPathExtension("mov"), as: .mov, Recipe(remix: Remix(framing: Framing(shape: .story, margin: .white))), progress: { _ in })
        equal(try await VideoFile(copy.appendingPathExtension("mov")).size, CGSize(width: 360, height: 640))
    }
    await test("another video plays behind, as often as needed") {
        let video = try await VideoFile(try await film("front.mov")), blue = try await film("blue.mov", size: CGSize(width: 320, height: 240), count: 15, color: CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)), copy = testRoot.appendingPathComponent("front-copy.mov")
        var backdrop = Backdrop()
        (backdrop.kind, backdrop.path) = (.own, blue.path)
        let recipe = Recipe(stand: Backdrops.stand(backdrop)), whole = try await recipe.film(of: video)
        equal(whole.pictures.count, 2); near(whole.length, video.length, 0.05)
        try await video.save(to: copy, as: .mov, recipe, progress: { _ in })
        let done = try await VideoFile(copy)
        near(done.length, video.length, 0.1); equal(done.size, video.size)
        // Nobody is in this video, so all of it is background, to the last second.
        for time in [0.2, 1, 1.8] { let point = Points(try await done.picture(at: time, side: 800))[0.1, 0.1]; expect(point[2] > 180 && point[0] < 70, "\(time): \(point)") }
    }
    await test("a frame of a video becomes a photo with everything that is done with it") {
        let video = try await VideoFile(try await film("frame.mov"))
        var recipe = Recipe(veil: Veil(style: CoverStyle(kind: .solid, softness: 0, color: 0x0000FF), areas: [Area(shape: .box, spot: Spot(x: 0.25, y: 0.2, width: 0.2, height: 0.2))]), remix: Remix(framing: Framing(isMirrored: true)))
        recipe.options.photoFormat = .png
        let photo = try await video.saveFrame(at: 1, recipe, nil) { testRoot.appendingPathComponent("frame.\($0)") }, points = try Points(photo)
        equal(photo.pathExtension, "png"); equal(points.width, 640); equal(points.height, 360)
        expect(isLike(points[0.75, 0.2], 0, 0, 255, 20), "the cover in the mirror: \(points[0.75, 0.2])"); expect(!isLike(points[0.25, 0.2], 0, 0, 255, 60))
        let square = points[0.5, 0.42]
        expect(square[0] > 180 && square[2] < 120, "in the middle after a second: \(square)")
    }
    await test("where a video was taken stays at home, unless it may go along") {
        let place = AVMutableMetadataItem()
        (place.identifier, place.value, place.dataType) = (.quickTimeMetadataLocationISO6709, "+50.4500+030.5200/" as NSString, kCMMetadataBaseDataType_UTF8 as String)
        let video = try await VideoFile(try await film("placed.mov", about: [place]))
        func says(_ url: URL) async throws -> Bool { try await AVURLAsset(url: url).load(.metadata).contains { $0.identifier == .quickTimeMetadataLocationISO6709 } }
        expect(try await says(video.asset.url), "the original has it")
        for keeps in [false, true] {
            let copy = testRoot.appendingPathComponent("placed-\(keeps).mov")
            var recipe = Recipe(remix: Remix(framing: Framing(isMirrored: true)))
            recipe.options.removesInfo = !keeps
            try await video.save(to: copy, as: .mov, recipe, progress: { _ in })
            equal(try await says(copy), keeps)
        }
    }
}

/// What is done with the files, and which part of a video is used.
@MainActor func deedTests() async {
    let suite = "com.ofkarat.goodside.tests.deeds", defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let settings = Settings(defaults: defaults), library = Library(settings: settings, notices: Notices())

    await test("an empty list is ready for what the page is for, until the user has said something else") {
        equal(library.deeds, [.blur])
        library.begin(with: .remix); equal(library.deeds, [.remix]); library.begin(with: .general); equal(library.deeds, [.remix]); library.begin(with: .mark); equal(library.deeds, [.mark])
        library.set(.blur, true); library.begin(with: .gif); equal(library.deeds, [.blur, .mark], "that was a choice")
        for deed in Deed.allCases { equal(Page.allCases.filter { $0.deed == deed }.count, 1) }
        equal(Deed.allCases.filter { $0.suits(.pdf) }, [.blur, .mark]); equal(Deed.allCases.filter { $0.suits(.photo) }, [.blur, .ground, .remix, .mark]); equal(Deed.allCases.filter { $0.suits(.video) }, Deed.allCases); equal(Deed.allCases.filter { $0.suits(.office) }, [.mark])
    }
    await test("a long video: five seconds are offered for a GIF, and never more than it can hold are taken") {
        library.set(.blur, false); library.set(.mark, false)
        library.add([try await film("long.mov", size: CGSize(width: 64, height: 48), count: 1260)])
        expect(await until { library.file?.phase == .ready })
        guard let file = library.file else { return expect(false, "no file") }
        near(file.length, 42, 0.5); equal(file.choice.cut, nil)
        file.position = 12
        library.set(.gif, true)
        near(file.choice.cut?.start ?? -1, 12, 0.01); near(file.choice.cut?.length ?? 0, GIFPlan.usual, 0.01)
        library.set(.gif, false)
        equal(file.choice.cut, nil, "what was only offered goes with it")
        library.set(.gif, true)
        library.cut(file, 2, 40, .gif)
        near(file.choice.cut?.start ?? 0, 2, 0.01); near(file.choice.cut?.end ?? 0, 32, 0.01, "the other end follows")
        library.cut(file, 2, 41, .gif)
        near(file.choice.cut?.end ?? 0, 41, 0.01); near(file.choice.cut?.start ?? 0, 11, 0.01, "also when the end is moved")
        library.useAll(of: file)
        near(file.choice.cut?.length ?? 0, GIFPlan.longest, 0.01)
        library.set(.gif, false)
        near(file.choice.cut?.length ?? 0, GIFPlan.longest, 0.01, "the user has chosen it, so it stays")
        library.undo.undo()
        near(file.choice.cut?.end ?? 0, 41, 0.01, "taken back")
        library.useAll(of: file)
        equal(file.choice.cut, nil, "a new version may be as long as the video")
        file.position = 20
        library.cut(file, from: true, .remix)
        near(file.choice.cut?.start ?? 0, 20, 0.01); near(file.choice.cut?.end ?? 0, file.length, 0.01); expect(library.does(.remix))
        file.position = 10
        library.cut(file, from: false, .remix)
        near(file.choice.cut?.end ?? 0, 10, 0.01); expect((file.choice.cut?.start ?? 99) < 10, "it moves to where the video stands")
    }
    await test("as the video is played, so its copy will be") {
        guard let file = library.file else { return expect(false, "no file") }
        settings.remix.speed = 150; settings.remix.isSilent = true
        var reel = library.reel(for: file)
        equal(reel.cut, file.choice.cut); near(reel.speed, 1.5, 1e-9); expect(reel.isSilent && reel.isRound && reel.rate == nil)
        library.set(.gif, true); settings.gif.way = .both; settings.gif.speed = 200
        reel = library.reel(for: file)
        near(reel.speed, 3, 1e-9); equal(reel.way, .both); equal(reel.rate, 15); expect(reel.isSilent)
        library.set(.gif, false); library.set(.remix, false)
        equal(library.reel(for: file), Reel()); expect(library.recipe(for: file).isEmpty)
        library.set(.remix, true); library.showsOriginal = true; settings.remix.framing.shape = .square; settings.remix.effect = .noir
        let original = library.preview(of: file)
        expect(original.remix?.changesColors == false && original.framing.shape == .square, "only the frame stays"); expect(library.recipe(for: file).remix?.effect == .noir)
        library.showsOriginal = false
    }
    defaults.removePersistentDomain(forName: suite)
}
