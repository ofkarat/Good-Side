// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

@MainActor func markTests() async {
    let sizes = [CGSize(width: 4000, height: 3000), CGSize(width: 1080, height: 1920), CGSize(width: 595, height: 842), CGSize(width: 320, height: 200)]

    await test("the pattern is equally thick on a photo, a video and a page") {
        var mark = Mark()
        mark.text = "KARAT"
        let counts = sizes.map { size -> Int in
            let letter = MarkPlan.letter(size, mark), plan = MarkPlan(size: size, piece: CGSize(width: letter * 3.4, height: letter * 0.75), mark: mark)
            return plan.pattern().filter { CGRect(origin: .zero, size: size).contains($0) }.count
        }
        expect(counts.allSatisfy { (85...115).contains($0) }, "\(counts)")
    }
    await test("a single mark stands as a whole in the picture, in each of the nine places") {
        for size in sizes {
            for angle in [0.0, 30.0, -90.0] as [Double] {
                for place in 0..<9 {
                    var mark = Mark()
                    (mark.isPattern, mark.place, mark.angle) = (false, place, angle)
                    let piece = CGSize(width: size.width * 0.2, height: size.width * 0.03), spot = MarkPlan(size: size, piece: piece, mark: mark).single
                    let turn = CGFloat(angle) * .pi / 180, box = CGSize(width: abs(piece.width * cos(turn)) + abs(piece.height * sin(turn)), height: abs(piece.width * sin(turn)) + abs(piece.height * cos(turn)))
                    expect(CGRect(origin: .zero, size: size).contains(CGRect(x: spot.x - box.width / 2, y: spot.y - box.height / 2, width: box.width, height: box.height)), "\(size) \(place) \(angle)")
                    if place % 3 == 0 { expect(spot.x < size.width / 2) }
                    if place < 3 { expect(spot.y > size.height / 2, "the upper row") }
                }
            }
        }
    }
    await test("a mark that moves never leaves the picture and is the same every time") {
        for motion in [Mark.Motion.drift, .jump] {
            var mark = Mark()
            (mark.isPattern, mark.motion, mark.angle) = (false, motion, 0)
            let size = CGSize(width: 1000, height: 500), plan = MarkPlan(size: size, piece: CGSize(width: 100, height: 20), mark: mark)
            var places: Set<Int> = []
            for step in 0..<600 {
                let (place, strength) = plan.spot(at: Double(step) / 10)
                expect(place.x >= 50 && place.x <= 950 && place.y >= 10 && place.y <= 490, "\(motion) \(place)"); expect(strength >= 0 && strength <= 1)
                equal(plan.spot(at: Double(step) / 10).place, place)
                places.insert(Int(place.x / 100))
            }
            expect(places.count > 5, "\(motion) \(places)")
        }
    }
    await test("the ready styles set everything but the text and the color, and the first of them is there from the beginning") {
        var mark = Mark()
        expect(mark.has(.quiet))
        (mark.text, mark.font, mark.ink) = ("KARAT", .futura, .own)
        for look in Mark.Look.allCases {
            mark.take(look)
            expect(mark.has(look)); equal(Mark.Look.allCases.filter(mark.has).count, 1)
            equal(mark.text, "KARAT"); equal(mark.ink, .own)
        }
    }
    await test("every font is on this Mac") {
        for font in MarkFont.allCases { if let name = font.fileName { equal(NSFont(name: name, size: 12)?.fontName, name) } }
        equal(Set(MarkFont.allCases.map(\.title)).count, MarkFont.allCases.count)
    }
    await test("the letters are really there: white on dark, dark on light, and as strong as wished") {
        for (isDark, gray) in [(false, 0.2), (true, 0.9)] {
            var mark = Mark()
            (mark.text, mark.opacity, mark.isPattern, mark.place, mark.angle, mark.size) = ("▇▇▇▇", 50, false, 4, 0, 400)
            let size = CGSize(width: 400, height: 300), painter = MarkPainter(mark: mark, logo: nil, isDark: isDark)
            let image = drawn(400, 300) { context in
                context.setFillColor(CGColor(gray: gray, alpha: 1))
                context.fill(CGRect(origin: .zero, size: size))
                painter.draw(in: context, size: size)
            }
            let points = Points(image), edge = Points(drawn(1, 1) { $0.setFillColor(CGColor(gray: gray, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 1, height: 1)) })[0, 0][0]
            equal(points[0.02, 0.02][0], edge, "the corner stays")
            if isDark { expect(points[0.45, 0.5][0] < edge - 60, "\(points[0.45, 0.5])") } else { expect(points[0.45, 0.5][0] > edge + 60, "\(points[0.45, 0.5])") }
        }
        var empty = Mark()
        empty.text = "   \n"
        expect(MarkPainter(mark: empty, logo: nil, isDark: false).isEmpty)
        empty.usesPicture = true
        expect(MarkPainter(mark: empty, logo: nil, isDark: false).isEmpty)
    }
    await test("a layer over a photo and the same mark on a page look the same") {
        var mark = Mark()
        (mark.text, mark.opacity) = ("KARAT", 100)
        let size = CGSize(width: 600, height: 400), painter = MarkPainter(mark: mark, logo: nil, isDark: true)
        let gray = drawn(600, 400) { $0.setFillColor(CGColor(gray: 0.8, alpha: 1)); $0.fill(CGRect(origin: .zero, size: size)) }
        let page = Points(drawn(600, 400) { context in
            context.draw(gray, in: CGRect(origin: .zero, size: size))
            painter.draw(in: context, size: size)
        })
        guard let layer = MarkLayer(painter, size: size, isVideo: false), let photo = Picture.drawn(layer.lay(over: CIImage(cgImage: gray), at: 0)).map(Points.init) else { return expect(false, "no layer") }
        var different = 0
        for y in 0..<40 { for x in 0..<60 where abs(page[(Double(x) + 0.5) / 60, (Double(y) + 0.5) / 40][0] - photo[(Double(x) + 0.5) / 60, (Double(y) + 0.5) / 40][0]) > 40 { different += 1 } }
        expect(different < 40, "\(different) of 2400 points")
    }
}
