// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage
import CoreText
import Foundation

private typealias Joints = [Figure.Joint: (Double, Double)]

/// Somebody who stands and faces the viewer. The torso is 200 long, and the middle of the hips is where everything is counted from.
private let standing: Joints = [
    .nose: (0, -292), .leftEye: (15, -305), .rightEye: (-15, -305), .leftEar: (35, -300), .rightEar: (-35, -300), .leftShoulder: (66, -200), .rightShoulder: (-66, -200), .leftElbow: (80, -80), .rightElbow: (-80, -80),
    .leftWrist: (90, 25), .rightWrist: (-90, 25), .leftHip: (43, 0), .rightHip: (-43, 0), .leftKnee: (45, 168), .rightKnee: (-45, 168), .leftAnkle: (45, 338), .rightAnkle: (-45, 338),
]

private let sheet = CGSize(width: 1000, height: 1000)

/// The same person in the middle of the sheet, turned by this many degrees.
private func figure(_ joints: Joints = standing, turn: Double = 0, trust: Double = 0.9) -> Figure {
    let angle = turn * .pi / 180
    return Figure(joints: joints.mapValues { x, y in Figure.Place(point: CGPoint(x: 500 + x * cos(angle) - y * sin(angle), y: 500 + x * sin(angle) + y * cos(angle)), trust: trust) })
}

/// The middles of a part, counted like the joints above.
private func places(_ part: BodyPart, _ figure: Figure, turn: Double = 0) -> [(x: Double, y: Double)] {
    let angle = -turn * .pi / 180
    return (BodyMap(figure)?.parts([part], in: sheet) ?? []).map { seen in
        let x = seen.spot.x * 1000 - 500, y = seen.spot.y * 1000 - 500
        return (x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle))
    }.sorted { $0.0 < $1.0 }
}

@MainActor func bodyTests() async {
    await test("somebody who faces the viewer: every part is in its place, standing, lying and upside down") {
        for turn in stride(from: 0.0, to: 360, by: 30) {
            let person = figure(turn: turn)
            guard let map = BodyMap(person) else { return expect(false, "nobody") }
            near(Double(map.size), 200, 12, "\(turn)"); expect(map.front > 0.9 && !map.needsDepth, "\(turn): \(map.front)")
            let breasts = places(.breasts, person, turn: turn), hidden = places(.genitals, person, turn: turn), feet = places(.feet, person, turn: turn)
            equal(breasts.count, 2); equal(hidden.count, 1); equal(feet.count, 2); equal(places(.buttocks, person, turn: turn).count, 0, "not seen from the front")
            for (place, x) in zip(breasts, [-40.0, 40]) { near(place.x, x, 12, "\(turn)"); near(place.y, -136, 16, "\(turn)") }
            for place in hidden { near(place.x, 0, 8, "\(turn)"); near(place.y, 30, 14, "\(turn)") }
            for (place, x) in zip(feet, [-45.0, 45]) { near(place.x, x, 14, "\(turn)"); near(place.y, 362, 16, "\(turn)") }
        }
    }
    await test("seen from behind the breasts are not there, but the buttocks are") {
        let person = figure(standing.mapValues { (-$0.0, $0.1) })
        expect((BodyMap(person)?.front ?? 1) < -0.9)
        equal(places(.breasts, person).count, 0); equal(places(.buttocks, person).count, 1)
        for place in places(.buttocks, person) { near(place.x, 0, 8); near(place.y, 26, 14) }
    }
    await test("seen from the side the breasts are ahead and the buttocks behind") {
        var joints = standing.mapValues { ($0.0 * 0.12, $0.1) }
        // The nose looks to the right.
        (joints[.nose], joints[.leftEar], joints[.rightEar]) = ((38, -292), (2, -300), (-2, -300))
        for (person, way) in [(figure(joints), 1.0), (figure(joints.mapValues { (-$0.0, $0.1) }), -1)] {
            guard let ahead = places(.breasts, person).first, let behind = places(.buttocks, person).first else { return expect(false, "nothing found") }
            expect(ahead.x * way > 12, "\(ahead)"); expect(behind.x * way < -12, "\(behind)")
        }
    }
    await test("a joint of somebody else makes nobody a giant") {
        var joints = standing
        joints[.leftAnkle] = (900, 1200)
        expect((BodyMap(figure(joints))?.size ?? 999) < 320, "\(BodyMap(figure(joints))?.size ?? 0)")
        expect((BodyMap(figure(joints), most: 150)?.size ?? 999) <= 150)
        for seen in BodyMap(figure(joints))?.parts(BodyPart.places, in: sheet) ?? [] { expect(seen.spot.width < 0.35 && seen.spot.height < 0.35, "\(seen)") }
    }
    await test("what must be in the picture and is not seen is said") {
        let whole = figure(), upper = figure(standing.filter { ![.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle].contains($0.key) }), lower = figure(standing.filter { [.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle].contains($0.key) })
        equal(BodyMap(whole)?.missed(in: sheet), []); equal(BodyMap(upper)?.missed(in: sheet), [.genitals, .buttocks]); equal(BodyMap(lower)?.missed(in: sheet), [.breasts])
        equal(BodyMap(upper)?.missed(in: CGSize(width: 1000, height: 440)), [], "the hips are below the picture")
        var guess = whole
        guess.isRough = true
        equal(BodyMap(guess)?.missed(in: sheet), BodyPart.places)
        expect(BodyMap(figure(trust: 0.1)) == nil, "nothing is seen well")
    }
    await test("in a video one bad frame is not worth a word, half a second is") {
        func film(_ bad: Range<Int>) -> [SeenFrame] { (0..<30).map { SeenFrame(time: Double($0) / 10, isCut: $0 == 0, missed: bad.contains($0) ? [.genitals] : [], seen: []) } }
        equal(FileItem.missed(film(4..<6), isVideo: true), []); equal(FileItem.missed(film(4..<12), isVideo: true), [.genitals]); equal(FileItem.missed(film(4..<5), isVideo: false), [.genitals], "every page counts")
    }
    await test("the same person is counted once, two people are two") {
        let one = figure(), moved = one.moved(6, -4), other = one.moved(320, 0)
        equal(Figure.single([one, moved]).count, 1); equal(Figure.single([one, other]).count, 2)
        // What one look has missed comes from the other.
        let half = Figure(joints: moved.joints.filter { $0.key != .leftAnkle }), rest = Figure.single([half, Figure(joints: one.joints.mapValues { .init(point: $0.point, trust: 0.5) })])
        equal(rest.count, 1); expect(rest.first?.point(.leftAnkle) != nil)
    }
    await test("the look into the depth counts only when it has seen the same person in the same size") {
        let one = figure(), small = Figure(joints: one.joints.mapValues { .init(point: CGPoint(x: 500 + ($0.point.x - 500) * 0.4, y: 500 + ($0.point.y - 500) * 0.4), trust: 0.3) })
        expect(one.agrees(with: one.moved(8, 8))); expect(!one.agrees(with: small)); expect(!one.agrees(with: one.moved(700, 0)))
        // Without hips of its own it takes over those of the other look, and only then.
        var upper = figure(standing.filter { ![.leftHip, .rightHip].contains($0.key) }), deep = one
        deep.front = Figure.Front(across: 0, down: 0, near: 1)
        upper.complete(with: deep)
        expect(upper.isWhole && upper.isRough && upper.front == deep.front)
    }
    await test("a face nobody has found as a face is where the eyes and the nose are") {
        guard let face = BodyMap(figure())?.face(in: sheet) else { return expect(false, "no face") }
        near(face.box.x, 0.5, 0.01); near(face.box.y, 0.2, 0.03); expect(face.box.width > 0.05 && face.box.width < 0.12, "\(face.box)"); near(face.eyes.y, 0.195, 0.01)
        expect(BodyMap(figure(standing.filter { ![.nose, .leftEye, .rightEye].contains($0.key) }))?.face(in: sheet) == nil, "from behind")
    }
}

@MainActor func sceneTests() async {
    await test("an empty wall: nobody is there") {
        let wall = drawn(640, 480) { $0.setFillColor(CGColor(gray: 0.6, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 640, height: 480)) }, picture = CIImage(cgImage: wall)
        expect(!Ground.holdsPeople(wall)); expect(Ground.mask(of: picture) == nil)
        for isExact in [false, true] {
            let mask = PeopleFinder(isExact: isExact).mask(of: picture, at: 0)
            equal(mask.extent, CGRect(x: 0, y: 0, width: 640, height: 480)); expect(Picture.drawn(mask).map(Points.init).map { $0[0.5, 0.5][0] < 20 } ?? false)
        }
        let seen = try Searcher(wish: .init(body: true, text: true)).look(at: picture)
        equal(seen.seen, []); equal(seen.missed, [])
    }
    await test("words are found where they stand, whatever they say") {
        let page = drawn(1200, 800) { context in
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 800))
            for (text, place) in [("KARAT 2026", CGPoint(x: 100, y: 600)), ("+1 555 0100", CGPoint(x: 700, y: 150))] {
                context.textPosition = place
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: CTFontCreateWithName("Helvetica-Bold" as CFString, 60, nil)])), context)
            }
        }
        let seen = try Searcher(wish: .init(text: true)).look(at: CIImage(cgImage: page)).seen
        equal(seen.map(\.part), [.text, .text])
        for (x, y) in [(0.23, 0.225), (0.73, 0.785)] {
            guard let line = seen.first(where: { abs($0.spot.y - y) < 0.06 }) else { return expect(false, "nothing at \(y): \(seen)") }
            near(line.spot.x, x, 0.06); expect(line.spot.width > 0.22 && line.spot.width < 0.4 && line.spot.height > 0.05 && line.spot.height < 0.14, "\(line.spot)")
        }
        equal(try Searcher(wish: .init()).look(at: CIImage(cgImage: page)).seen, [], "only when it is wanted")
    }
    await test("whoever has looked for more has looked for less too") {
        typealias Wish = Searcher.Wish
        expect(Wish([.feet, .text]).holds(Wish([.face])) && Wish([.feet]).holds(Wish([.breasts])) && !Wish([.feet]).holds(Wish([.text])) && !Wish([.face]).holds(Wish([.eyes, .genitals])))
        equal(Wish([.feet]).and(Wish([.text])), Wish(body: true, text: true)); equal(Wish([.face, .eyes]), Wish())
    }
}
