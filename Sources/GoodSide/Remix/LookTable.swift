// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import CoreImage

/// What a look does to a single color. Plain arithmetic with numbers from 0 to 1, as the eye sees them.
struct ColorRecipe: Equatable, Sendable {
    struct Tone: Equatable, Sendable {
        var red, green, blue: Double
        init(_ red: Double, _ green: Double, _ blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }
        static let none = Tone(0, 0, 0)
    }

    /// 1 leaves the colors as they are, 0 takes them away.
    var saturation = 1.0
    /// More of it where there is little.
    var vibrance = 0.0
    /// Around the middle: 0 changes nothing.
    var contrast = 0.0
    var light = 0.0
    /// From blue to yellow, from green to pink.
    var warmth = 0.0, tint = 0.0
    /// How much lighter the darkest places become.
    var fade = 0.0
    /// What is added to the dark and to the light places.
    var shadows = Tone.none, lights = Tone.none
    /// Without colors: how much of each of them the gray is made of.
    var gray: Tone?

    func apply(_ red: Double, _ green: Double, _ blue: Double) -> (Double, Double, Double) {
        var color = [red, green, blue]
        // Warmth: the light of a lamp has more red and less blue.
        color[0] *= 1 + 0.22 * warmth
        color[2] *= 1 - 0.26 * warmth
        color[0] *= 1 + 0.08 * tint
        color[1] *= 1 - 0.1 * tint
        color[2] *= 1 + 0.08 * tint
        var bright = 0.299 * color[0] + 0.587 * color[1] + 0.114 * color[2]
        if let gray {
            let value = gray.red * red + gray.green * green + gray.blue * blue
            (color, bright) = ([value, value, value], value)
        } else {
            let most = color.max() ?? 0, least = color.min() ?? 0, own = most > 0 ? (most - least) / most : 0
            let share = saturation * (1 + vibrance * (1 - own))
            color = color.map { bright + ($0 - bright) * share }
        }
        color = color.map { value in
            var value = min(max(value, 0), 1)
            // Light bends the middle and leaves black and white where they are.
            value = pow(value, pow(2, -light))
            let steep = value * value * (3 - 2 * value)
            value += (steep - value) * contrast
            return fade + value * (1 - fade)
        }
        let dark = pow(1 - min(max(bright, 0), 1), 2), clear = pow(min(max(bright, 0), 1), 2)
        color[0] += shadows.red * dark + lights.red * clear
        color[1] += shadows.green * dark + lights.green * clear
        color[2] += shadows.blue * dark + lights.blue * clear
        return (min(max(color[0], 0), 1), min(max(color[1], 0), 1), min(max(color[2], 0), 1))
    }

    // MARK: On a picture

    private static let side = 33
    private static let space = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let lock = NSLock()
    private static var known: [(recipe: ColorRecipe, share: Double, table: Data)] = []

    /// Every color in it is looked up in a table: for a video this is quicker than anything else. "share": how much of it is seen.
    func apply(to picture: CIImage, share: Double, keepsBrightest: Bool = false) -> CIImage {
        let table = Self.table(self, share), side = Self.side
        func look(_ picture: CIImage) -> CIImage {
            picture.applyingFilter("CIColorCubeWithColorSpace", parameters: ["inputCubeDimension": side, "inputCubeData": table, "inputColorSpace": Self.space])
        }
        guard keepsBrightest else { return look(picture) }
        // What is brighter than white goes past the table and is added again.
        let rest = picture.applyingFilter("CIColorMatrix", parameters: ["inputBiasVector": CIVector(x: -1, y: -1, z: -1, w: 0)])
            .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0), "inputMaxComponents": CIVector(x: 64, y: 64, z: 64, w: 0)])
        return rest.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: look(picture)]).cropped(to: picture.extent)
    }

    private static func table(_ recipe: ColorRecipe, _ share: Double) -> Data {
        if let found = lock.withLock({ known.first { $0.recipe == recipe && $0.share == share }?.table }) { return found }
        var numbers = [Float](repeating: 1, count: side * side * side * 4)
        let step = 1 / Double(side - 1)
        for blue in 0..<side {
            for green in 0..<side {
                for red in 0..<side {
                    let own = (Double(red) * step, Double(green) * step, Double(blue) * step), new = recipe.apply(own.0, own.1, own.2), place = ((blue * side + green) * side + red) * 4
                    numbers[place] = Float(own.0 + (new.0 - own.0) * share)
                    numbers[place + 1] = Float(own.1 + (new.1 - own.1) * share)
                    numbers[place + 2] = Float(own.2 + (new.2 - own.2) * share)
                }
            }
        }
        let table = numbers.withUnsafeBufferPointer { Data(buffer: $0) }
        lock.withLock {
            known.append((recipe, share, table))
            // A slider leaves a new one with every step.
            if known.count > 40 { known.removeFirst(20) }
        }
        return table
    }
}
