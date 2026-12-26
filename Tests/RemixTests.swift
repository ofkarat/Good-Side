// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AVFoundation
import CoreImage
import Foundation

private let sizes = [CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1920), CGSize(width: 4000, height: 3000), CGSize(width: 640, height: 426), CGSize(width: 500, height: 500)]

/// Every shape, with margins and without, mirrored, turned, from closer, and with the middle elsewhere.
private func framings() -> [Framing] {
    var all: [Framing] = []
    for shape in Framing.Shape.allCases {
        for margin in Framing.Margin.allCases {
            for turns in 0..<4 {
                for (isMirrored, zoom, x, y, side) in [(false, 100.0, 0.5, 0.5, 0), (true, 130, 0.35, 0.6, 0), (false, 260, 0.9, 0.1, 0), (true, 100, 0.5, 0.5, 90)] { all.append(Framing(shape: shape, margin: margin, isMirrored: isMirrored, turns: turns, zoom: zoom, x: x, y: y, side: side)) }
            }
        }
    }
    return all
}

/// A gray picture with a red square in one place, and green above it: so it can be told which way round it is.
private func signed(_ size: CGSize, _ spot: Spot) -> CGImage {
    drawn(Int(size.width), Int(size.height)) { context in
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        let place = CGRect(x: spot.left * size.width, y: (1 - spot.top - spot.height) * size.height, width: spot.width * size.width, height: spot.height * size.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(place)
        context.setFillColor(CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1))
        context.fill(CGRect(x: place.minX, y: place.maxY, width: place.width, height: place.height))
    }
}

@MainActor func framingTests() async {
    await test("a shape is cut out of the picture as large as it can be, or all of the picture goes into it") {
        for size in sizes {
            for shape in Framing.Shape.allCases {
                let cut = Framing(shape: shape), full = Framing(shape: shape, margin: .fog), ratio = shape.ratio.map { $0.across / $0.down } ?? Double(size.width / size.height), short = Double(min(size.width, size.height))
                for framing in [cut, full] {
                    let copy = framing.size(of: size)
                    near(Double(copy.width / copy.height), ratio, ratio * 6 / short, "\(size) \(framing)")
                    expect(shape == .own || (Int(copy.width) % 2 == 0 && Int(copy.height) % 2 == 0), "a video needs even sides"); expect(Double(min(copy.width, copy.height)) <= short + 1, "\(size) \(framing): \(copy)")
                }
                let part = cut.part(of: size), all = full.part(of: size)
                expect(part.minX > -1e-9 && part.minY > -1e-9 && part.maxX < 1 + 1e-9 && part.maxY < 1 + 1e-9 && max(part.width, part.height) > 1 - 1e-9, "\(size) \(shape): \(part)")
                expect(all.minX < 1e-9 && all.minY < 1e-9 && all.maxX > 1 - 1e-9 && all.maxY > 1 - 1e-9 && min(all.width, all.height) < 1 + 1e-9, "\(size) \(shape): \(all)")
            }
        }
        equal(Framing(shape: .story, margin: .fog).size(of: CGSize(width: 1920, height: 1080)), CGSize(width: 1080, height: 1920), "a wide video in a story")
        equal(Framing(shape: .square).size(of: CGSize(width: 1920, height: 1080)), CGSize(width: 1080, height: 1080))
        equal(Framing(turns: 1).size(of: CGSize(width: 640, height: 426)), CGSize(width: 426, height: 640), "lying down")
        equal(Framing(side: 1080).size(of: CGSize(width: 3840, height: 2160)), CGSize(width: 1920, height: 1080), "smaller, in the shape it has")
        equal(Framing(shape: .story, margin: .fog, side: 720).size(of: CGSize(width: 1920, height: 1080)), CGSize(width: 720, height: 1280), "smaller, in another shape")
        equal(Framing(side: 2160).size(of: CGSize(width: 1280, height: 960)), CGSize(width: 1280, height: 960), "never larger than it was")
    }
    await test("a picture that stays as it is is not touched") {
        let picture = CIImage(cgImage: chessboard(301, 203))
        for framing in [Framing(), Framing(margin: .white), Framing(turns: 4)] { expect(framing.isUsual); equal(framing.size(of: picture.extent.size), picture.extent.size); expect(framing.apply(to: picture) === picture) }
    }
    await test("a place in the file and the same place in the copy: there and back") {
        let spot = Spot(x: 0.42, y: 0.55, width: 0.2, height: 0.1, turn: 25)
        for size in sizes {
            for framing in framings() {
                let map = FramingMap(framing, size), seen = map.seen(spot), back = map.kept(seen)
                expect(abs(back.x - spot.x) < 1e-6 && abs(back.y - spot.y) < 1e-6 && abs(back.width - spot.width) < 1e-6 && abs(back.height - spot.height) < 1e-6 && abs(back.turn - spot.turn) < 1e-6, "\(size) \(framing): \(back)")
                // The sides keep their shape in pixels, however the picture lies.
                let copy = framing.size(of: size), shape = spot.width * size.width / (spot.height * size.height), other = seen.width * copy.width / (seen.height * copy.height)
                near(Double(other / shape), 1, 1e-6, "\(size) \(framing)")
            }
        }
    }
    await test("what is painted lies where the covers think it does") {
        let size = CGSize(width: 400, height: 260), spot = Spot(x: 0.45, y: 0.55, width: 0.06, height: 0.08), picture = CIImage(cgImage: signed(size, spot))
        for framing in framings() {
            let place = FramingMap(framing, size).seen(spot), above = FramingMap(framing, size).seen(Spot(x: spot.x, y: spot.y - spot.height, width: spot.width, height: spot.height))
            guard let points = Picture.drawn(framing.apply(to: picture)).map(Points.init) else { return expect(false, "nothing drawn") }
            equal(CGSize(width: points.width, height: points.height), framing.size(of: size), "\(framing)")
            func isInside(_ spot: Spot) -> Bool { spot.x > 0.05 && spot.x < 0.95 && spot.y > 0.05 && spot.y < 0.95 }
            if isInside(place) { expect(isLike(points[place.x, place.y], 255, 0, 0, 30), "\(framing): \(points[place.x, place.y]) at \(place)") }
            if isInside(above) { expect(isLike(points[above.x, above.y], 0, 255, 0, 30), "\(framing): \(points[above.x, above.y]) at \(above)") }
        }
    }
    await test("the margins: white, black or the picture itself out of focus") {
        let picture = CIImage(cgImage: drawn(300, 200) { $0.setFillColor(CGColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 200)) })
        for (margin, red, green, blue) in [(Framing.Margin.white, 255, 255, 255), (.black, 0, 0, 0), (.fog, 42, 84, 167)] {
            guard let points = Picture.drawn(Framing(shape: .story, margin: margin).apply(to: picture)).map(Points.init) else { return expect(false, "nothing drawn") }
            for y in [0.03, 0.97] { expect(isLike(points[0.5, y], red, green, blue, 10), "\(margin): \(points[0.5, y])") }
            expect(isLike(points[0.5, 0.5], 51, 102, 204), "\(margin), the picture: \(points[0.5, 0.5])"); equal(points[0.02, 0.02][3], 255)
        }
    }
}

@MainActor func lookTests() async {
    await test("every look changes the picture and leaves it whole") {
        let picture = CIImage(cgImage: drawn(320, 200) { context in
            for (number, color) in [(0.9, 0.5, 0.35), (0.25, 0.5, 0.8), (0.35, 0.65, 0.3), (0.85, 0.85, 0.8), (0.12, 0.1, 0.14)].enumerated() {
                context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
                context.fill(CGRect(x: number * 64, y: 0, width: 64, height: 200))
            }
        })
        guard let plain = Picture.drawn(picture).map(Points.init) else { return expect(false, "no picture") }
        for effect in Effect.allCases {
            guard let points = Picture.drawn(RemixPainter.paint(Remix(effect: effect), at: 1, on: picture)).map(Points.init) else { return expect(false, "\(effect)") }
            equal(points.width, 320); equal(points.height, 200)
            let places = (0..<5).map { (Double($0) * 0.2 + 0.1, 0.5) }, far = places.reduce(0) { sum, place in sum + (0..<3).reduce(0) { $0 + abs(points[place.0, place.1][$1] - plain[place.0, place.1][$1]) } }
            expect(effect == .none ? far == 0 : far > 40, "\(effect): \(far)")
            for place in places { equal(points[place.0, place.1][3], 255, "\(effect)") }
            // Half of it is seen half.
            if let colors = effect.colors { for part in [0.0, 0.5, 1] { let (red, green, blue) = colors.apply(part, part, part); expect([red, green, blue].allSatisfy { $0 >= 0 && $0 <= 1 }, "\(effect)") } }
            if [.mono, .silver, .noir].contains(effect) { for place in places { let point = points[place.0, place.1]; expect(point[0..<3].max()! - point[0..<3].min()! < 16, "\(effect) is gray: \(point)") } }
        }
        expect(!Remix(effect: .noir, strength: 0).changesColors && Remix(effect: .noir).changesColors && !Remix().changesColors)
    }
    await test("the table of a look gives what its arithmetic says") {
        for gray in [0.0, 0.2, 0.5, 0.8, 1] {
            let picture = CIImage(cgImage: drawn(20, 20) { $0.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 20, height: 20)) })
            for effect in [Effect.mono, .noir] {
                guard let colors = effect.colors, let point = Picture.drawn(colors.apply(to: picture, share: 1)).map({ Points($0)[0.5, 0.5] }) else { return expect(false, "nothing drawn") }
                near(Double(point[0]), colors.apply(gray, gray, gray).0 * 255, 6, "\(effect) \(gray)")
            }
        }
    }
    await test("the sliders: the middle changes nothing, and each of them does what it says") {
        let picture = CIImage(cgImage: chessboard(80, 60)), gray = CIImage(cgImage: drawn(40, 40) { $0.setFillColor(CGColor(srgbRed: 0.5, green: 0.45, blue: 0.4, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) })
        expect(RemixPainter.paint(Remix(), at: 0, on: picture) === picture)
        func point(_ tuning: Tuning) -> [Int] { Picture.drawn(RemixPainter.paint(Remix(tuning: tuning), at: 0, on: gray)).map { Points($0)[0.5, 0.5] } ?? [0, 0, 0, 0] }
        let plain = point(Tuning())
        expect(point(Tuning(light: 60))[1] > plain[1] + 20 && point(Tuning(light: -60))[1] < plain[1] - 20, "light")
        expect(point(Tuning(warmth: 80))[0] > plain[0] + 8 && point(Tuning(warmth: 80))[2] < plain[2] - 8 && point(Tuning(warmth: -80))[2] > plain[2] + 8, "warmth")
        let pale = point(Tuning(color: -100))
        expect(abs(pale[0] - pale[2]) < 6 && point(Tuning(color: 100))[0] - point(Tuning(color: 100))[2] > plain[0] - plain[2], "colors: \(pale)")
    }
    await test("a surprise is another one every time, and never too much") {
        var remix = Remix()
        for number in 0..<200 {
            let before = remix
            remix.shuffle()
            expect(remix.effect != .none && remix.effect != before.effect && remix.framing.isMirrored != before.framing.isMirrored, "\(number)")
            expect((60...100).contains(remix.strength) && (102...112).contains(remix.framing.zoom) && (95...105).contains(remix.speed) && remix.changesColors, "\(remix)")
            equal(remix.framing.shape, .own, "the shape is a choice of its own")
        }
    }
}

@MainActor func gifTests() async {
    /// A square on its way over a quiet wall.
    func way(_ count: Int) -> [GIFWriter.Picture] {
        (0..<count).map { number in
            var bytes = GIFWriter.Picture(repeating: 0, count: 60 * 40 * 3)
            for y in 0..<40 {
                for x in 0..<60 {
                    let isSquare = x >= number * 8 && x < number * 8 + 12 && y >= 14 && y < 26, place = (y * 60 + x) * 3
                    (bytes[place], bytes[place + 1], bytes[place + 2]) = isSquare ? (230, 40, 60) : (90, 120, 150)
                }
            }
            return bytes
        }
    }

    await test("a GIF is what macOS reads out of it: every picture, its colors and its time") {
        let file = testRoot.appendingPathComponent("written.gif"), pictures = way(6)
        try GIFWriter(width: 60, height: 40).write(pictures, waits: [7, 7, 20, 7, 7, 7]).write(to: file)
        equal(try PhotoFile(file).frames, 6)
        for number in 0..<6 {
            let points = try Points(file, frame: number), x = (Double(number) * 8 + 6) / 60
            equal(points.width, 60); equal(points.height, 40)
            expect(isLike(points[x, 0.5], 230, 40, 60, 24), "\(number): \(points[x, 0.5])"); expect(isLike(points[0.98, 0.05], 90, 120, 150, 24), "\(number): \(points[0.98, 0.05])")
            // Where the square was a moment ago there is the wall again.
            if number > 1 { expect(isLike(points[(Double(number - 2) * 8 + 2) / 60, 0.5], 90, 120, 150, 24), "\(number): the way behind it") }
            near(((info(file, number)[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? 0, number == 2 ? 0.2 : 0.07, 0.001)
        }
    }
    await test("a picture in which nothing moves only makes the one before stay longer") {
        let file = testRoot.appendingPathComponent("still.gif"), one = way(2)
        try GIFWriter(width: 60, height: 40).write([one[0], one[0], one[0], one[1]], waits: [10, 10, 10, 10]).write(to: file)
        equal(try PhotoFile(file).frames, 2)
        near(((info(file, 0)[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? 0, 0.3, 0.001)
    }
    await test("forward, backward, and there and back without a seam") {
        var plan = GIFPlan()
        equal(plan.order(4), [0, 1, 2, 3]); plan.way = .backward; equal(plan.order(4), [3, 2, 1, 0]); plan.way = .both; equal(plan.order(4), [0, 1, 2, 3, 2, 1]); equal(plan.order(2), [0, 1]); equal(plan.order(1), [0])
        equal(plan.size(of: CGSize(width: 1920, height: 1080)), CGSize(width: 480, height: 270)); equal(plan.size(of: CGSize(width: 300, height: 200)), CGSize(width: 300, height: 200), "never larger than the video")
        let waits = GIFMaker.waits((0..<31).map { Double($0) / 15 }, to: 31.0 / 15)
        equal(waits.count, 31); equal(waits.reduce(0, +), 207, "as long as the video"); expect(waits.allSatisfy { (6...7).contains($0) }, "\(waits)")
    }
    await test("a piece of a video becomes a GIF, with everything else that is done with it") {
        let video = try await VideoFile(try await film("for a gif.mov")), file = testRoot.appendingPathComponent("made.gif")
        var plan = GIFPlan(), recipe = Recipe(remix: Remix(framing: Framing(shape: .square, isMirrored: true)), cut: Cut(start: 0.5, end: 1.5))
        (plan.side, plan.rate, plan.way) = (200, 10, .both)
        recipe.gif = plan
        try await GIFMaker(video: video, recipe: recipe, plan: plan).save(to: file) { _ in }
        let made = try PhotoFile(file)
        equal(made.size, CGSize(width: 200, height: 200)); expect((17...20).contains(made.frames), "\(made.frames)")
        // The square goes from the left to the right in the video, so in the mirror it comes from the right, and in the middle of the GIF it turns back.
        func place(_ frame: Int) throws -> Double {
            let points = try Points(file, frame: frame), found = (0..<100).filter { let point = points[(Double($0) + 0.5) / 100, 0.42]; return point[0] > 170 && point[2] < 130 }
            return found.isEmpty ? -1 : Double(found.reduce(0, +)) / Double(found.count) / 100
        }
        let first = try place(0), middle = try place(made.frames / 2), last = try place(made.frames - 1)
        expect(first > middle + 0.3 && last > middle + 0.2, "\(first) \(middle) \(last)")
        recipe.remix?.framing.side = 160
        try await GIFMaker(video: video, recipe: recipe, plan: plan).save(to: file) { _ in }
        equal(try PhotoFile(file).size, CGSize(width: 160, height: 160), "smaller already without the GIF"); near(try place(0), first, 0.05)
    }
}
