// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// What a GIF is made like. One for all videos; which part of a video it shows, every video knows by itself.
struct GIFPlan: Codable, Equatable, Sendable {
    /// "both": there and back again, without a seam.
    enum Way: String, Codable, CaseIterable, Sendable { case forward, backward, both }

    /// The longer side in pixels.
    var side = 480
    /// Pictures in a second.
    var rate = 15
    var way = Way.forward
    /// In percent.
    var speed = 100.0
    /// In megabytes. 0: however large it gets.
    var most = 15

    static let sides = [320, 480, 640, 800], rates = [10, 15, 20, 25], limits = [0, 5, 10, 15, 25]
    /// What is offered first of a long video, and what fits into a GIF at all, in seconds.
    static let usual = 5.0, longest = 30.0

    /// The size of the GIF for a picture of this size. It never gets larger than that.
    func size(of size: CGSize, less: Double = 1) -> CGSize {
        let share = min(1, Double(side) / Double(max(size.width, size.height, 1))) * less
        return CGSize(width: max(16, (size.width * share).rounded()), height: max(16, (size.height * share).rounded()))
    }

    /// The pictures one after another, by their numbers.
    func order(_ count: Int) -> [Int] {
        switch way {
        case .forward: return Array(0..<count)
        case .backward: return (0..<count).reversed()
        case .both: return Array(0..<count) + (count > 2 ? (1..<(count - 1)).reversed() : [])
        }
    }
}
