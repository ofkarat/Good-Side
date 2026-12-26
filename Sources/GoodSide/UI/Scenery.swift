// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// What lies behind everything in three of the themes: a cloud of stars, hills in the fog, and the red lamp of a darkroom.
/// It is the same every time, and nothing in it makes the window lighter than "tone" does.
struct Scenery: View {
    let look: AppTheme
    let tone: Tone

    var body: some View {
        Canvas { context, size in
            switch look {
            case .night: sky(context, size)
            case .fog: hills(context, size)
            case .darkroom: room(context, size)
            case .light, .dark: break
            }
        }
    }

    /// Looks like chance, but is always the same.
    private func chance(_ number: Int) -> CGFloat { MarkPlan.chance(number) }

    private func glow(_ context: GraphicsContext, _ middle: CGPoint, _ radius: CGFloat, _ color: Color, flat: CGFloat = 1) {
        var context = context
        context.translateBy(x: middle.x, y: middle.y)
        context.scaleBy(x: 1, y: flat)
        context.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [color, color.opacity(0.35), .clear]), center: .zero, startRadius: 0, endRadius: radius))
    }

    // MARK: The sky

    private func sky(_ context: GraphicsContext, _ size: CGSize) {
        let side = max(size.width, size.height), strength = tone.alpha
        // The clouds lie along a slanting band, as the Milky Way does.
        for (x, y, radius, hex, share, flat) in [(0.86, 0.1, 0.34, 0xB57BE8, 0.75, 0.6), (0.66, 0.3, 0.3, 0x7A6BE8, 0.6, 0.55), (1.0, 0.36, 0.26, 0xE87BC0, 0.55, 0.7),
                                                 (0.3, 0.86, 0.34, 0x5D6BD8, 0.55, 0.5), (0.05, 1.0, 0.3, 0xC46BD8, 0.6, 0.6)] as [(CGFloat, CGFloat, CGFloat, UInt32, Double, CGFloat)] {
            glow(context, CGPoint(x: size.width * x, y: size.height * y), side * radius, Tone(hex, strength * share).color, flat: flat)
        }
        for number in 0..<Int(size.width * size.height / 5200) {
            let place = CGPoint(x: chance(number * 3 + 1) * size.width, y: chance(number * 3 + 2) * size.height), kind = chance(number * 3 + 3)
            let radius = kind > 0.96 ? 1.3 : kind > 0.75 ? 0.9 : 0.6
            context.fill(Path(ellipseIn: CGRect(x: place.x - radius, y: place.y - radius, width: radius * 2, height: radius * 2)), with: .color(.white.opacity((0.12 + 0.5 * Double(kind)) * min(1, strength * 5))))
        }
    }

    // MARK: Hills

    private func hills(_ context: GraphicsContext, _ size: CGSize) {
        // A pale sun, and four ridges: the farther, the paler.
        glow(context, CGPoint(x: size.width * 0.78, y: size.height * 0.2), size.height * 0.34, .white.opacity(0.7))
        for ridge in 0..<4 {
            let level = size.height * (0.56 + 0.12 * CGFloat(ridge)), wave = size.height * (0.05 + 0.012 * CGFloat(ridge)), start = chance(ridge + 40) * 9
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            for step in 0...80 {
                let x = CGFloat(step) / 80, turn = Double(x) * (5.5 + Double(ridge) * 1.7) + Double(start)
                let y = level + wave * CGFloat(sin(turn) + 0.45 * sin(turn * 2.3 + 1) + 0.2 * sin(turn * 5.1))
                path.addLine(to: CGPoint(x: x * size.width, y: y))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            let color = Tone(tone.hex, tone.alpha * (0.28 + 0.24 * Double(ridge))).color
            // The fog lies in the valleys.
            context.fill(path, with: .linearGradient(Gradient(colors: [color, color.opacity(0.15)]), startPoint: CGPoint(x: 0, y: level - wave * 1.6), endPoint: CGPoint(x: 0, y: level + size.height * 0.2)))
        }
    }

    // MARK: The darkroom

    /// The red lamp under the ceiling.
    private func room(_ context: GraphicsContext, _ size: CGSize) {
        glow(context, CGPoint(x: size.width * 0.9, y: size.height * 0.04), max(size.width, size.height) * 0.62, tone.color)
    }
}

/// In the darkroom two photos hang on a line, still wet: under the menu, where they are in nobody's way.
struct DryingLine: View {
    var body: some View {
        Canvas { context, size in
            guard size.height > 180 else { return }
            let top = max(30, size.height * 0.2)
            func line(_ share: CGFloat) -> CGPoint { CGPoint(x: size.width * share, y: top + 88 * share * (1 - share)) }
            var string = Path()
            string.move(to: line(0))
            for step in 1...24 { string.addLine(to: line(CGFloat(step) / 24)) }
            context.stroke(string, with: .color(Tone(0xFFD9CC, 0.24).color), lineWidth: 1)
            // On the first one the moon is still up, on the second one it has gone into the fog.
            for (share, turn, height, isSunk) in [(0.3, -4, 80, false), (0.72, 5, 54, true)] as [(CGFloat, Double, CGFloat, Bool)] {
                var own = context
                let place = line(share)
                own.translateBy(x: place.x, y: place.y)
                own.rotate(by: .degrees(turn))
                let paper = CGRect(x: -31, y: 5, width: 62, height: height), picture = paper.insetBy(dx: 5, dy: 5)
                own.fill(Path(roundedRect: paper, cornerRadius: 1.5), with: .color(Tone(0xFFC9B8, 0.2).color))
                own.fill(Path(picture), with: .color(Tone(0x1A0506, 0.6).color))
                own.fill(Path(ellipseIn: CGRect(x: -11, y: isSunk ? picture.minY + 13 : picture.minY + 14, width: 22, height: 22)), with: .color(Tone(0xFFC9B8, isSunk ? 0.2 : 0.42).color))
                for (start, width, down) in [(-20, 26, 15), (-6, 26, 9)] as [(CGFloat, CGFloat, CGFloat)] {
                    own.fill(Path(roundedRect: CGRect(x: start, y: picture.maxY - down, width: width, height: 3), cornerRadius: 1.5), with: .color(Tone(0xFFC9B8, 0.42).color))
                }
                // The peg
                own.fill(Path(roundedRect: CGRect(x: -2.5, y: -5, width: 5, height: 15), cornerRadius: 1), with: .color(Tone(0xFFD9CC, 0.55).color))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
