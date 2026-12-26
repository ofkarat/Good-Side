// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreGraphics
import CoreImage
import Foundation

private func spot(_ x: Double, _ y: Double = 0.5, _ width: Double = 0.1, _ height: Double = 0.2) -> Spot { Spot(x: x, y: y, width: width, height: height) }

/// A face in every frame, ten times a second.
private func film(_ count: Int, cuts: Set<Int> = [0], _ x: (Double) -> Double?, score: Double = 0.8) -> [SeenFrame] {
    (0..<count).map { number in
        let time = Double(number) / 10
        return SeenFrame(time: time, isCut: cuts.contains(number), seen: x(time).map { [Seen(part: .face, score: score, spot: spot($0))] } ?? [])
    }
}

@MainActor func areaTests() async {
    await test("a place between two moments, and a bar that turns the shorter way") {
        let path = [Moment(time: 1, spot: spot(0.2)), Moment(time: 3, spot: spot(0.6))]
        near(path.spot(at: 2)!.x, 0.4, 1e-9); near(path.spot(at: 0)!.x, 0.2, 1e-9); near(path.spot(at: 9)!.x, 0.6, 1e-9)
        var a = spot(0.5), b = spot(0.5)
        (a.turn, b.turn) = (80, -80)
        near(a.toward(b, 0.5).turn, 90, 1e-9)
        near(spot(0.5).shares(with: spot(0.5)), 1, 1e-6); equal(spot(0.1).shares(with: spot(0.9)), 0)
    }
    await test("the same thing or another one, also at the edge of the picture") {
        let half = Spot(left: -0.03, top: 0.31, width: 0.15, height: 0.27), whole = Spot(left: -0.14, top: 0.24, width: 0.28, height: 0.5)
        expect(half.isAbout(whole) && whole.isAbout(half) && half.isCut && whole.isCut)
        expect(!half.isAbout(spot(0.5)) && !spot(0.5).isCut && !Spot(left: -0.2, top: 0.3, width: 0.1, height: 0.1).isAbout(half))
        let both = half.together(whole)
        near(both.left, -0.14, 1e-9); near(both.top, 0.24, 1e-9); near(both.width, 0.28, 1e-9); near(both.height, 0.5, 1e-9)
    }
    await test("a cover that stands still is moved for the whole video, one that follows only around this moment") {
        var still = Area(shape: .oval, spot: spot(0.5))
        still.put(spot(0.7), at: 4)
        near(still.spot(at: 0)!.x, 0.7, 1e-9)
        var moving = Area(shape: .oval, spot: spot(0.1))
        moving.take((0...50).map { Moment(time: Double($0) / 10, spot: spot(0.1 + Double($0) / 100)) })
        moving.put(spot(0.5), at: 2)
        near(moving.spot(at: 2)!.x, 0.5, 1e-9); near(moving.spot(at: 4)!.x, 0.5, 1e-9); near(moving.spot(at: 1)!.x, 0.2, 1e-9)
        expect(moving.spot(at: 2.3)!.x > 0.33 && moving.spot(at: 2.3)!.x < 0.5, "softly in between")
    }
    await test("a cover is there only from its beginning to its end") {
        var area = Area(shape: .box, spot: spot(0.5))
        (area.start, area.end) = (1, 2)
        expect(area.spot(at: 0.9) == nil && area.spot(at: 1) != nil && area.spot(at: 2) != nil && area.spot(at: 2.1) == nil)
    }
    await test("eyes under a covered face need no cover of their own, unless the face is left open") {
        let face = Track(id: 0, part: .face, moments: [Moment(time: 0, spot: spot(0.5, 0.5, 0.2, 0.3))], start: 0, end: 5, score: 1)
        let eyes = Track(id: 1, part: .eyes, moments: [Moment(time: 0, spot: spot(0.5, 0.45, 0.1, 0.03))], start: 0, end: 5, score: 1)
        var veil = Veil(parts: [.face, .eyes], tracks: [face, eyes])
        equal(veil.covers(at: 1).map(\.shape), [.oval])
        veil.spared = [0]
        equal(veil.covers(at: 1).map(\.shape), [.bar]); equal(veil.covers(at: 6), [])
        veil.parts = []
        expect(veil.isEmpty)
    }
    await test("the same strength hides a small face and one that fills the picture") {
        let picture = CGSize(width: 1080, height: 1920)
        for kind in CoverStyle.Kind.allCases {
            let small = CoverMeasure(style: CoverStyle(kind: kind), picture: picture, place: CGSize(width: 90, height: 120)), large = CoverMeasure(style: CoverStyle(kind: kind), picture: picture, place: CGSize(width: 900, height: 1200))
            // The fog reaches farther than an eye is wide.
            expect(small.radius > 90 * 0.2 && large.radius > 900 * 0.09, "\(small.radius) \(large.radius)")
            expect(small.block <= 30 && large.block > 100, "\(small.block) \(large.block)")
        }
    }
    await test("three levels, each one hides more, and what the user has set by hand is none of them") {
        var style = CoverStyle()
        equal(style.level, .usual, "to begin with")
        var strength = 0.0
        for level in CoverStyle.Level.allCases { style.take(level); equal(style.level, level); expect(style.strength > strength); strength = style.strength }
        style.softness += 1
        equal(style.level, nil); equal(style.kind, .fog, "the kind is a choice of its own")
        equal(Set(Scenario.allCases.map(\.parts)).count, Scenario.allCases.count); expect(!Scenario.allCases.contains { $0.parts.isEmpty })
    }
    await test("a sticker hides what it lies on, and words are taken apart instead") {
        let board = CIImage(cgImage: chessboard(600, 400)), spot = Spot(x: 0.5, y: 0.5, width: 0.3, height: 0.45), style = CoverStyle(kind: .sticker, sticker: "🔴")
        guard let sign = CoverPainter.drawing("🔴"), let points = Picture.drawn(CoverPainter.paint(Veil(style: style, areas: [Area(shape: .oval, spot: spot)]), at: 0, on: board) { CIImage() }).map(Points.init) else { return expect(false, "nothing drawn") }
        expect(sign.extent.width > 300 && sign.extent.height > 300, "\(sign.extent)")
        for (x, y) in [(0.5, 0.5), (0.4, 0.5), (0.6, 0.5), (0.5, 0.32), (0.5, 0.68)] { expect(points[x, y][0] > 150 && points[x, y][1] < points[x, y][0] - 60, "\(x) \(y): \(points[x, y])") }
        expect(points.roughness(0.02...0.2, 0.1...0.9) > 100, "beside it")
        let words = Track(id: 0, part: .text, moments: [Moment(time: 0, spot: spot)], start: 0, end: 1, score: 1)
        guard let text = Picture.drawn(CoverPainter.paint(Veil(style: style, parts: [.text], tracks: [words]), at: 0, on: board) { CIImage() }).map(Points.init) else { return expect(false, "nothing drawn") }
        expect(text.roughness(0.42...0.58, 0.35...0.65) < 40 && abs(text[0.5, 0.5][0] - text[0.5, 0.5][1]) < 10, "gray squares: \(text[0.5, 0.5])")
        expect(CoverPainter.drawing("") != nil, "something is always there")
    }
    await test("a new cover between two corners, also a turned one") {
        let size = CGSize(width: 1000, height: 500), new = AreaLayer.stretched(Spot(x: 0, y: 0, width: 0, height: 0), from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200), size)
        near(new.x, 0.2, 1e-9); near(new.y, 0.3, 1e-9); near(new.width, 0.2, 1e-9); near(new.height, 0.2, 1e-9)
        var turned = spot(0.5)
        turned.turn = 90
        let other = AreaLayer.stretched(turned, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200), size)
        near(other.width, 0.1, 1e-9); near(other.height, 0.4, 1e-9)
    }
}

@MainActor func trackTests() async {
    await test("a face on its way is one track, and a short gap is filled") {
        let tracks = TrackBuilder(length: 6).tracks(film(60) { (2.0..<2.6).contains($0) ? nil : 0.2 + $0 * 0.08 })
        equal(tracks.count, 1); near(tracks[0].start, 0, 1e-9); expect(tracks[0].end >= 6)
        near(tracks[0].spot(at: 2.3)!.x, 0.2 + 2.3 * 0.08, 0.01, "in the gap")
    }
    await test("a face that the edge cuts through is as large as both looks say, and its mirror image is nobody") {
        func face(_ left: Double, _ width: Double, _ score: Double = 0.7) -> Searcher.Face { Searcher.Face(score: score, box: Spot(left: left, top: 0.3, width: width, height: 0.3), up: CGVector(dx: 0, dy: -1), eyes: spot(left + width / 2, 0.4, width, 0.05)) }
        let faces = Searcher.Face.single([face(-0.03, 0.15, 0.9), face(0.6, 0.2)], mirrored: [face(-0.14, 0.28), face(0.59, 0.24), face(-0.3, 0.25), face(0.95, 0.12)])
        equal(faces.count, 3)
        near(faces[0].box.left, -0.14, 1e-9); near(faces[0].box.width, 0.28, 1e-9); near(faces[1].box.width, 0.2, 1e-9, "a whole face stays"); near(faces[2].box.left, 0.95, 1e-9)
        // The brows and the chin are not the whole face.
        let whole = face(0.4, 0.2).whole
        near(whole.width, 0.224, 1e-9); near(whole.height, 0.39, 1e-9); expect(whole.y < 0.45)
    }
    await test("the parts of a picture for a closer look cover all of it, and what one of them cuts through is whole in another") {
        for (parts, share) in [(Searcher.Part.halves, 0.6), (Searcher.Part.thirds, 0.4), (Searcher.Part.quarters, 0.28)] {
            let side = share * 0.09
            for x in stride(from: side / 2, to: 1 - side / 2, by: 0.013) { for y in stride(from: side / 2, to: 1 - side / 2, by: 0.029) {
                let place = Spot(x: x, y: y, width: side, height: side)
                guard let part = parts.first(where: { !$0.cuts($0.own(place)) && (0...1).contains($0.own(place).x) && (0...1).contains($0.own(place).y) }) else { return expect(false, "\(share): \(x) \(y)") }
                let back = part.whole(part.own(place))
                expect(abs(back.x - place.x) < 1e-9 && abs(back.y - place.y) < 1e-9 && abs(back.width - side) < 1e-9)
            } }
        }
    }
    await test("the surroundings of a face are a square of points, and they stay in the picture") {
        let size = CGSize(width: 1920, height: 1080)
        for (x, y) in [(0.5, 0.5), (0.01, 0.02), (0.99, 0.97)] {
            let part = Searcher.Part.around(Spot(x: x, y: y, width: 0.02, height: 0.04), in: size)
            near(part.width * 1920, 5 * 0.04 * 1080, 1e-6); near(part.height * 1080, 5 * 0.04 * 1080, 1e-6)
            expect(part.x >= 0 && part.y >= 0 && part.x + part.width <= 1 + 1e-9 && part.y + part.height <= 1 + 1e-9 && part.x <= x && part.x + part.width >= x)
        }
        near(Searcher.Part.around(Spot(x: 0.5, y: 0.5, width: 0.3, height: 0.5), in: size).height, 1, 1e-9, "never larger than the picture")
    }
    await test("over the edge of the picture a cover goes a little earlier in and later out") {
        let inside = TrackBuilder(length: 6).tracks(film(60) { (2.0..<4.0).contains($0) ? 0.5 : nil }), edge = TrackBuilder(length: 6).tracks(film(60) { (2.0..<4.0).contains($0) ? 0.02 : nil })
        equal(inside.count, 1); equal(edge.count, 1)
        expect(edge[0].start < inside[0].start - 0.4 && edge[0].end > inside[0].end + 0.4, "\(edge[0].start) \(inside[0].start) \(edge[0].end) \(inside[0].end)")
    }
    await test("a cover seen shortly before the end stays to the end, and one seen shortly after the beginning is there from the beginning") {
        let tracks = TrackBuilder(length: 6.1).tracks(film(60) { (0.3..<5.65).contains($0) ? 0.5 : nil })
        equal(tracks.count, 1); equal(tracks[0].start, 0); expect(tracks[0].end > 6.1, "\(tracks[0].end)")
    }
    await test("whoever goes fast has gone just as fast before, or has stood: the cover holds both") {
        let tracks = TrackBuilder(length: 6).tracks(film(60) { (2.0..<4.0).contains($0) ? 0.2 + ($0 - 2) * 0.3 : nil })
        equal(tracks.count, 1)
        let first = tracks[0].moments.first { $0.time > 1.95 }!.spot, before = tracks[0].spot(at: 1.8)!, after = tracks[0].spot(at: 4.2)!
        expect(before.left < first.left - 0.05 && before.left + before.width > first.x, "\(before)"); expect(after.left + after.width > 0.79 + 0.05 + 0.05, "\(after)")
        expect((2.0..<4.0).contains(tracks[0].best.time), "a moment when it was there: \(tracks[0].best.time)")
        let still = TrackBuilder(length: 6).tracks(film(60) { (2.0..<4.0).contains($0) ? 0.5 : nil })
        near(still[0].spot(at: 1.8)!.width, 0.1, 1e-6)
    }
    await test("no cover crosses from one scene into another") {
        let tracks = TrackBuilder(length: 4).tracks(film(40, cuts: [0, 20]) { $0 < 2 ? 0.3 : 0.31 })
        equal(tracks.count, 2)
        expect(tracks[0].end < 2 && tracks[1].start > 1.8 && tracks[1].start <= 2, "\(tracks[0].end) \(tracks[1].start)")
    }
    await test("two faces that pass each other stay two") {
        let frames = (0..<40).map { number -> SeenFrame in
            let time = Double(number) / 10
            return SeenFrame(time: time, isCut: number == 0, seen: [Seen(part: .face, score: 0.9, spot: spot(0.1 + time * 0.2, 0.4)), Seen(part: .face, score: 0.8, spot: spot(0.9 - time * 0.2, 0.55))])
        }
        let tracks = TrackBuilder(length: 4).tracks(frames)
        equal(tracks.count, 2)
        for track in tracks { expect(abs(track.moments.first!.spot.x - track.moments.last!.spot.x) > 0.7) }
    }
    await test("a glimpse is chance, and so is what nobody is sure of") {
        equal(TrackBuilder(length: 2).tracks(film(20, { $0 == 0.7 ? 0.5 : nil }, score: 0.45)).count, 0)
        equal(TrackBuilder(length: 2).tracks(film(20, { _ in 0.5 }, score: 0.3)).count, 0)
        equal(TrackBuilder(length: 2).tracks(film(20, { _ in 0.5 }, score: 0.45)).count, 1)
    }
    await test("photos and pages stand for themselves") {
        let tracks = TrackBuilder(length: nil).tracks([SeenFrame(time: 0, isCut: true, seen: [Seen(part: .face, score: 0.9, spot: spot(0.3))]), SeenFrame(time: 1, isCut: true, seen: [Seen(part: .face, score: 0.9, spot: spot(0.3))])])
        equal(tracks.map(\.start), [0, 1]); expect(tracks[1].spot(at: 0) == nil)
    }
    await test("a turned look finds the same place") {
        // The right half of the upper edge: after a turn to the right it is the lower half of the right edge.
        let place = Spot(x: 0.75, y: 0.1, width: 0.3, height: 0.1), turned = Spot(x: 0.9, y: 0.75, width: 0.1, height: 0.3), left = Spot(x: 0.1, y: 0.25, width: 0.1, height: 0.3)
        for (turn, seen) in [(Searcher.Turn.right, turned), (.left, left), (.over, Spot(x: 0.25, y: 0.9, width: 0.3, height: 0.1)), (.none, place)] {
            let back = turn.back(seen)
            near(back.x, place.x, 1e-9, "\(turn)"); near(back.y, place.y, 1e-9, "\(turn)"); near(back.width, place.width, 1e-9, "\(turn)"); near(back.height, place.height, 1e-9, "\(turn)")
        }
    }
    await test("seen twice is counted once") {
        let all = [Seen(part: .face, score: 0.7, spot: spot(0.5)), Seen(part: .face, score: 0.9, spot: spot(0.505)), Seen(part: .face, score: 0.6, spot: spot(0.5, 0.5, 0.03, 0.05)), Seen(part: .eyes, score: 0.9, spot: spot(0.5))]
        let kept = Searcher.single(all)
        equal(kept.count, 2); equal(kept.first { $0.part == .face }?.score, 0.9)
    }
}
