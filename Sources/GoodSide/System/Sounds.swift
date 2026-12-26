// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit

/// One short sound: fog settles, and two small bells ring in it. It is made of tones on the spot, so the app carries no recordings.
@MainActor
enum Sounds {
    private static var ready: NSSound?
    private nonisolated static let rate = 44_100.0

    static func play() {
        let player = ready ?? NSSound(data: file(samples()))
        ready = player
        player?.stop()
        player?.volume = 0.55
        player?.play()
    }

    nonisolated static func samples() -> [Double] {
        var sum = [Double](repeating: 0, count: Int(rate * 1.25))
        func add(at start: Double, _ length: Double, _ value: (Double) -> Double) {
            let first = Int(start * rate)
            for index in first..<min(sum.count, first + Int(length * rate)) { sum[index] += value(Double(index - first) / rate) }
        }
        // The fog: a breath of noise that grows darker.
        var seed: UInt32 = 20_261_224, low = 0.0, band = 0.0
        add(at: 0, 0.62) { time in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Double(seed) / Double(UInt32.max) * 2 - 1, share = time / 0.62
            let pull = 2 * sin(.pi * 1500 * pow(0.2, share) / rate)
            low += pull * band
            band += pull * (noise - low - 0.7 * band)
            return low * pow(sin(.pi * pow(share, 0.7)), 2) * 0.42
        }
        // The bells, a fifth apart. The second one rings longer.
        for (start, tone, fade) in [(0.16, 659.3, 0.16), (0.31, 987.8, 0.25)] {
            add(at: start, 1.25 - start) { time in
                let attack = min(1, time / 0.006)
                let body = sin(2 * .pi * tone * time) * exp(-time / fade), ring = sin(2 * .pi * tone * 3.01 * time) * exp(-time / (fade * 0.25)) * 0.12
                return attack * attack * (body + ring) * 0.4
            }
        }
        // Both ends are silent, so that nothing clicks.
        let edge = Int(rate * 0.03)
        for index in 0..<edge { sum[sum.count - 1 - index] *= Double(index) / Double(edge) }
        return sum
    }

    /// A WAV file in memory: one channel, 16 bits.
    private static func file(_ samples: [Double]) -> Data {
        var data = Data()
        func text(_ text: String) { data.append(contentsOf: text.utf8) }
        func number<Number: FixedWidthInteger>(_ value: Number) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        text("RIFF"); number(UInt32(36 + samples.count * 2)); text("WAVEfmt ")
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(rate)); number(UInt32(rate) * 2); number(UInt16(2)); number(UInt16(16))
        text("data"); number(UInt32(samples.count * 2))
        for sample in samples { number(Int16(max(-1, min(1, sample)) * 32_000)) }
        return data
    }
}
