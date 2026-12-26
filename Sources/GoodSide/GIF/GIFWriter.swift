// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// Writes a GIF. One set of colors serves all pictures, what has not changed is left out, and the points between two colors stand still from
/// picture to picture: that is what makes the file small and the picture calm.
struct GIFWriter {
    let width, height: Int
    /// How different a point has to be to be drawn anew, from 0 to 255.
    var patience = 9
    /// How far the points between two colors reach.
    var spread = 20

    /// Three bytes for every point, from the upper left corner.
    typealias Picture = [UInt8]

    /// The last color is none: there the picture before shines through.
    private static let colors = 255, clear: UInt8 = 255

    /// "waits": how long every picture stays, in hundredths of a second.
    func write(_ pictures: [Picture], waits: [Int], repeats: Bool = true, progress: (Double) -> Void = { _ in }) -> Data {
        precondition(pictures.count == waits.count && pictures.allSatisfy { $0.count == width * height * 3 })
        let palette = Palette(pictures, most: Self.colors)
        var file = Array("GIF89a".utf8)
        func put(_ values: Int...) { for value in values { file += [UInt8(value & 255), UInt8(value >> 8 & 255)] } }
        put(width, height)
        file += [0xF7, 0, 0] as [UInt8]
        for number in 0..<256 {
            let color: (UInt8, UInt8, UInt8) = number < palette.colors.count ? palette.colors[number] : (0, 0, 0)
            file += [color.0, color.1, color.2]
        }
        if repeats, pictures.count > 1 {
            file += [0x21, 0xFF, 11] as [UInt8]
            file += Array("NETSCAPE2.0".utf8)
            file += [3, 1, 0, 0, 0] as [UInt8]
        }

        var finder = Finder(palette), shown = Picture(), points = [UInt8](repeating: 0, count: width * height), packer = Packer(), wait = -1
        for (number, picture) in pictures.enumerated() {
            let isFirst = number == 0
            var left = width, right = -1, top = height, bottom = -1
            if isFirst {
                shown = picture
                (left, right, top, bottom) = (0, width - 1, 0, height - 1)
            }
            picture.withUnsafeBufferPointer { new in
                shown.withUnsafeMutableBufferPointer { old in
                    points.withUnsafeMutableBufferPointer { points in
                        for y in 0..<height {
                            for x in 0..<width {
                                let place = y * width + x, start = place * 3, red = Int(new[start]), green = Int(new[start + 1]), blue = Int(new[start + 2])
                                if !isFirst {
                                    if abs(red - Int(old[start])) <= patience, abs(green - Int(old[start + 1])) <= patience, abs(blue - Int(old[start + 2])) <= patience {
                                        points[place] = Self.clear
                                        continue
                                    }
                                    (old[start], old[start + 1], old[start + 2]) = (new[start], new[start + 1], new[start + 2])
                                    left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
                                }
                                let shift = Self.pattern[(y & 7) << 3 | (x & 7)] * spread / 128
                                points[place] = finder.find(red + shift, green + shift, blue + shift)
                            }
                        }
                    }
                }
            }
            // Nothing has moved: the picture before stays longer.
            if right < 0, wait >= 0 {
                let before = Int(file[wait]) | Int(file[wait + 1]) << 8, longer = min(65_535, before + waits[number])
                (file[wait], file[wait + 1]) = (UInt8(longer & 255), UInt8(longer >> 8))
                continue
            }
            file += [0x21, 0xF9, 4, isFirst ? 0x04 : 0x05] as [UInt8]
            wait = file.count
            put(max(2, waits[number]))
            file += [Self.clear, 0, 0x2C] as [UInt8]
            let across = right - left + 1, down = bottom - top + 1
            put(left, top, across, down)
            file += [0, 8] as [UInt8]
            packer.pack(points, width, left, top, across, down, into: &file)
            progress(Double(number + 1) / Double(pictures.count))
        }
        file.append(0x3B)
        return Data(file)
    }

    /// The order in which the points of a square of eight become darker, from -64 to 63.
    private static let pattern: [Int] = {
        func value(_ x: Int, _ y: Int) -> Int {
            var value = 0
            for bit in 0..<3 { value |= ((x ^ y) >> bit & 1) << (5 - 2 * bit) | (y >> bit & 1) << (4 - 2 * bit) }
            return value
        }
        return (0..<64).map { value($0 & 7, $0 >> 3) * 2 - 63 }
    }()

    // MARK: Colors

    /// The colors that are seen most, as far from one another as possible.
    struct Palette {
        private(set) var colors: [(UInt8, UInt8, UInt8)] = []

        private struct Heap { var red = 0.0, green = 0.0, blue = 0.0, count = 0.0 }

        init(_ pictures: [Picture], most: Int) {
            // Counted in small cubes of colors. A part of the points is enough.
            var heaps = [Heap](repeating: Heap(), count: 32_768)
            let points = pictures.reduce(0) { $0 + $1.count / 3 }, step = max(1, points / 1_500_000)
            heaps.withUnsafeMutableBufferPointer { heaps in
                var skip = 0
                for picture in pictures {
                    picture.withUnsafeBufferPointer { bytes in
                        var place = skip
                        let count = bytes.count / 3
                        while place < count {
                            let start = place * 3, red = bytes[start], green = bytes[start + 1], blue = bytes[start + 2], number = Int(red >> 3) << 10 | Int(green >> 3) << 5 | Int(blue >> 3)
                            heaps[number].red += Double(red)
                            heaps[number].green += Double(green)
                            heaps[number].blue += Double(blue)
                            heaps[number].count += 1
                            place += step
                        }
                        skip = place - count
                    }
                }
            }
            // The eye sees green best and blue worst.
            var middles: [[Double]] = [], weights: [Double] = []
            for heap in heaps where heap.count > 0 {
                middles.append([heap.red / heap.count, heap.green / heap.count, heap.blue / heap.count])
                // A small thing of a color of its own counts for more than its size.
                weights.append(pow(heap.count, 0.7))
            }
            guard !middles.isEmpty else {
                colors = [(0, 0, 0)]
                return
            }
            let sight = [0.55, 0.77, 0.33]
            var boxes = [Array(middles.indices)]
            func spread(_ box: [Int]) -> (axis: Int, loss: Double) {
                var best = (axis: 1, loss: -1.0)
                guard box.count > 1 else { return best }
                let whole = box.reduce(0) { $0 + weights[$1] }
                for axis in 0..<3 {
                    let middle = box.reduce(0) { $0 + weights[$1] * middles[$1][axis] } / whole
                    let loss = box.reduce(0) { $0 + weights[$1] * pow((middles[$1][axis] - middle) * sight[axis], 2) }
                    if loss > best.loss { best = (axis, loss) }
                }
                return best
            }
            var losses = [spread(boxes[0])]
            while boxes.count < most, let place = losses.indices.max(by: { losses[$0].loss < losses[$1].loss }), losses[place].loss > 0.01 {
                let axis = losses[place].axis, box = boxes[place].sorted { middles[$0][axis] < middles[$1][axis] }, whole = box.reduce(0) { $0 + weights[$1] }
                let middle = box.reduce(0) { $0 + weights[$1] * middles[$1][axis] } / whole
                // Between two colors, and never an empty half.
                let cut = min(max(box.firstIndex { middles[$0][axis] > middle } ?? box.count / 2, 1), box.count - 1)
                boxes[place] = Array(box[..<cut])
                boxes.append(Array(box[cut...]))
                losses[place] = spread(boxes[place])
                losses.append(spread(boxes[boxes.count - 1]))
            }
            var found = boxes.map { box -> [Double] in
                let whole = box.reduce(0) { $0 + weights[$1] }
                return (0..<3).map { axis in box.reduce(0) { $0 + weights[$1] * middles[$1][axis] } / whole }
            }
            // Every color goes to the middle of what is nearest to it.
            for _ in 0..<3 {
                var sums = [[Double]](repeating: [0, 0, 0, 0], count: found.count)
                for number in middles.indices {
                    let point = middles[number]
                    var best = 0, least = Double.infinity
                    for (place, color) in found.enumerated() {
                        let red = (point[0] - color[0]) * sight[0], green = (point[1] - color[1]) * sight[1], blue = (point[2] - color[2]) * sight[2], far = red * red + green * green + blue * blue
                        if far < least { (best, least) = (place, far) }
                    }
                    for axis in 0..<3 { sums[best][axis] += point[axis] * weights[number] }
                    sums[best][3] += weights[number]
                }
                for place in found.indices where sums[place][3] > 0 { found[place] = (0..<3).map { sums[place][$0] / sums[place][3] } }
            }
            colors = found.map { (UInt8(min(255, $0[0].rounded())), UInt8(min(255, $0[1].rounded())), UInt8(min(255, $0[2].rounded()))) }
        }
    }

    /// The nearest color of the palette. What was asked once is known.
    private struct Finder {
        private let colors: [(Int, Int, Int)]
        private var known = [Int16](repeating: -1, count: 262_144)

        init(_ palette: Palette) { colors = palette.colors.map { (Int($0.0), Int($0.1), Int($0.2)) } }

        mutating func find(_ red: Int, _ green: Int, _ blue: Int) -> UInt8 {
            let red = min(max(red, 0), 255) >> 2, green = min(max(green, 0), 255) >> 2, blue = min(max(blue, 0), 255) >> 2, number = red << 12 | green << 6 | blue
            if known[number] >= 0 { return UInt8(known[number]) }
            var best = 0, least = Int.max
            for (place, color) in colors.enumerated() {
                let one = (red << 2 + 2) - color.0, two = (green << 2 + 2) - color.1, three = (blue << 2 + 2) - color.2, far = 30 * one * one + 59 * two * two + 11 * three * three
                if far < least { (best, least) = (place, far) }
            }
            known[number] = Int16(best)
            return UInt8(best)
        }
    }

    // MARK: Packing

    /// Lempel, Ziv and Welch, as every GIF has it: what has come before is said with one number.
    private struct Packer {
        private var keys = [Int32](repeating: -1, count: 16_384), codes = [UInt16](repeating: 0, count: 16_384)

        mutating func pack(_ points: [UInt8], _ line: Int, _ left: Int, _ top: Int, _ across: Int, _ down: Int, into file: inout [UInt8]) {
            let clear = 256, end = 257
            var next = 258, bits = 9, waiting = 0, count = 0, block: [UInt8] = []
            block.reserveCapacity(256)
            func flush() {
                guard !block.isEmpty else { return }
                file.append(UInt8(block.count))
                file += block
                block.removeAll(keepingCapacity: true)
            }
            func put(_ code: Int) {
                waiting |= code << count
                count += bits
                while count >= 8 {
                    block.append(UInt8(waiting & 255))
                    if block.count == 255 { flush() }
                    waiting >>= 8
                    count -= 8
                }
            }
            for place in keys.indices { keys[place] = -1 }
            put(clear)
            var before = -1
            for y in top..<(top + down) {
                for x in left..<(left + across) {
                    let point = Int(points[y * line + x])
                    guard before >= 0 else { before = point; continue }
                    let key = Int32(before << 8 | point)
                    var place = (point << 6 ^ before) & 16_383
                    while keys[place] >= 0, keys[place] != key { place = (place + 1) & 16_383 }
                    if keys[place] == key {
                        before = Int(codes[place])
                        continue
                    }
                    put(before)
                    if next < 4096 {
                        (keys[place], codes[place]) = (key, UInt16(next))
                        if next == 1 << bits, bits < 12 { bits += 1 }
                        next += 1
                    } else {
                        // The book is full: a new one begins.
                        put(clear)
                        for place in keys.indices { keys[place] = -1 }
                        (next, bits) = (258, 9)
                    }
                    before = point
                }
            }
            if before >= 0 { put(before) }
            put(end)
            if count > 0 { block.append(UInt8(waiting & 255)) }
            flush()
            file.append(0)
        }
    }
}
