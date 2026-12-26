// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

@MainActor func windowTests() async {
    await test("closer: what lies under the fingers stays there, and no empty place is shown") {
        let lens = Lens(), room = CGSize(width: 600, height: 500), whole = CGSize(width: 600, height: 400)
        lens.go(to: 3, at: .zero); equal(lens.zoom, 1, "nothing to look at yet")
        lens.measure(room, whole)
        equal(lens.frame, CGRect(x: 0, y: 50, width: 600, height: 400)); expect(lens.canGoIn && !lens.canGoOut)
        lens.go(to: 2, at: CGPoint(x: 100, y: 50))
        // Two thirds of the width and five eighths of the height were under the fingers.
        near(lens.frame.minX + lens.frame.width * 2 / 3, 400, 1e-6); near(lens.frame.minY + lens.frame.height * 5 / 8, 300, 1e-6)
        lens.move(10_000, 10_000); equal(lens.frame.origin, .zero)
        lens.move(-10_000, -10_000); near(lens.frame.maxX, 600, 1e-6); near(lens.frame.maxY, 500, 1e-6)
        lens.go(to: 99, at: .zero); equal(lens.zoom, 8); expect(!lens.canGoIn)
        lens.go(to: 0.2, at: .zero); equal(lens.zoom, 1); equal(lens.frame, CGRect(x: 0, y: 50, width: 600, height: 400))
        lens.step(1); equal(lens.zoom, 1.5); lens.step(1); equal(lens.zoom, 2); lens.step(-1); lens.step(-1); lens.step(-1); equal(lens.zoom, 1)
        lens.go(to: 4, at: CGPoint(x: -250, y: -100)); lens.measure(CGSize(width: 300, height: 260), CGSize(width: 300, height: 200))
        expect(lens.frame.minX <= 0 && lens.frame.minY <= 0 && lens.frame.maxX >= 300 && lens.frame.maxY >= 260, "a smaller window: \(lens.frame)")
        lens.reset(); equal(lens.zoom, 1)
    }
    await test("the panel: places stand side by side, the last one stays, and unknown words are of no harm") {
        var panel = PanelLayout()
        equal(panel.scheme, .usual); equal(panel.rows, [[.blur, .mark], [.copies]]); equal(panel.first, .blur)
        panel.choose(.full); equal(panel.rows, [[.blur, .ground, .remix], [.gif, .mark, .both], [.copies]], "three in a row at most")
        panel.move(from: 6, to: 1); equal(panel.rows, [[.blur], [.copies], [.ground, .remix, .gif], [.mark, .both]]); equal(panel.scheme, nil)
        panel.move(from: 1, to: 0); equal(panel.rows, [[.copies], [.blur, .ground, .remix], [.gif, .mark, .both]]); equal(panel.first, .blur); panel.move(from: 0, to: 99); equal(panel.rows.count, 3)
        panel.choose(.quick); equal(panel.rows, [[.blur, .mark]]); panel.set(.blur, false); panel.set(.mark, false)
        equal(panel.rows, [[.mark]]); expect(!panel.canTurnOff(.mark)); equal(panel.first, .mark); panel.set(.copies, true); expect(panel.canTurnOff(.copies) && !panel.canTurnOff(.mark))
        equal(try JSONDecoder().decode(PanelLayout.self, from: JSONEncoder().encode(panel)), panel)
        let other = try JSONDecoder().decode(PanelLayout.self, from: Data(#"{"order":["mark","teleport","mark"],"on":["teleport"],"hasHeader":false}"#.utf8))
        equal(other.order, [.mark, .blur, .ground, .remix, .gif, .both, .copies]); equal(other.on, PanelLayout().on); expect(!other.hasHeader)
        equal(PanelBlock.allCases.filter { $0.deeds.isEmpty }, [.copies]); equal(PanelBlock.both.deeds, [.blur, .mark])
    }
    await test("the panel stands under its sign, as a whole on the screen") {
        let screen = CGRect(x: 0, y: 72, width: 1512, height: 877), size = CGSize(width: 316, height: 290)
        for x in [2.0, 700, 1490] {
            let sign = CGRect(x: x, y: 949, width: 38, height: 33), face = PanelPlace.frame(size, under: sign, on: screen)
            expect(screen.contains(face) && face.maxY < sign.minY && face.maxY > sign.minY - 12, "\(face)"); expect(PanelPlace.window(around: face, on: screen).contains(face))
            let near = PanelPlace.approach(to: sign)
            expect(near.contains(sign) && near.contains(CGPoint(x: sign.midX, y: sign.minY - 20)) && !near.contains(CGPoint(x: sign.midX, y: sign.minY - 60)))
        }
    }
    await test("files that come near the moon open the panel; without files, or far away, it stays closed") {
        let watch = DragWatch(), moon = CGPoint(x: 900, y: 940), desk = CGPoint(x: 300, y: 300)
        var hasFiles = false, opened = 0, moves: [Bool] = []
        watch.isNear = { hypot($0.x - moon.x, $0.y - moon.y) < 40 }
        watch.carriesFiles = { hasFiles }
        watch.onArrive = { _ in opened += 1 }
        watch.onMove = { moves.append($1) }
        watch.look(.leftMouseDown, at: desk); watch.look(.leftMouseDragged, at: moon); watch.look(.leftMouseUp, at: moon)
        equal(opened, 0, "a window is dragged")
        hasFiles = true
        watch.look(.leftMouseDown, at: desk); watch.look(.leftMouseDragged, at: desk); equal(opened, 0)
        watch.look(.leftMouseDragged, at: moon); watch.look(.leftMouseDragged, at: moon); equal(opened, 1, "once")
        watch.look(.leftMouseDragged, at: desk); watch.look(.leftMouseUp, at: desk); equal(moves, [false, false, true])
        watch.look(.leftMouseUp, at: moon); equal(moves.count, 3, "it is over")
        // Watching begins and ends with the sign.
        watch.set(true); watch.set(true); watch.set(false)
    }
    await test("the window: first in the middle, later where it was left, always as a whole on a display") {
        let main = WindowPlace.Display(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), visible: CGRect(x: 0, y: 82, width: 1512, height: 867))
        let side = WindowPlace.Display(frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080), visible: CGRect(x: 1512, y: 0, width: 1920, height: 1055)), size = CGSize(width: 900, height: 660)
        equal(WindowPlace.frame(saved: nil, size: size, displays: [main], main: main), CGRect(x: 306, y: 186, width: 900, height: 660))
        let left = CGRect(x: 1700, y: 200, width: 900, height: 660)
        equal(WindowPlace.frame(saved: left, size: size, displays: [main, side], main: main), left)
        expect(main.visible.contains(WindowPlace.frame(saved: left, size: size, displays: [main], main: main)), "the other display is gone")
        expect(main.visible.contains(WindowPlace.frame(saved: CGRect(x: 100, y: -300, width: 900, height: 660), size: size, displays: [main], main: main)), "never behind the Dock")
    }
}
