// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// A part of the panel in the menu bar.
enum PanelBlock: String, Codable, CaseIterable {
    /// Places to drop files on: what happens to them there.
    case blur, ground, remix, gif, mark, both
    /// The copies made last.
    case copies
}

/// What the panel consists of: the blocks in their order, which of them are shown, and how it looks.
struct PanelLayout: Codable, Equatable {
    enum Scheme: CaseIterable {
        case quick, usual, full

        var blocks: [PanelBlock] {
            switch self {
            case .quick: return [.blur, .mark]
            case .usual: return [.blur, .mark, .copies]
            case .full: return PanelBlock.allCases
            }
        }
    }

    private(set) var order = PanelBlock.allCases
    private(set) var on = Set(Scheme.usual.blocks)
    /// The name of the app with "Open Window" and "Settings".
    var hasHeader = true
    /// Nil: the theme of the window.
    var theme: String?

    /// The rows of the panel, from top to bottom: neighbors to drop files on stand side by side, three of them at most.
    var rows: [[PanelBlock]] {
        order.filter(on.contains).reduce(into: []) { rows, block in
            if block != .copies, let row = rows.last, row.last != .copies, row.count < 3 { rows[rows.count - 1].append(block) } else { rows.append([block]) }
        }
    }

    /// The ready-made scheme this layout is equal to; the look does not matter.
    var scheme: Scheme? { order == PanelBlock.allCases ? Scheme.allCases.first { Set($0.blocks) == on } : nil }

    /// The first place to drop files on: what is dropped onto the moon itself goes there.
    var first: PanelBlock? { order.first { $0 != .copies && on.contains($0) } }

    // MARK: Changes

    mutating func choose(_ scheme: Scheme) {
        order = PanelBlock.allCases
        on = Set(scheme.blocks)
    }

    /// Without a place to drop files on the panel would be of no use: the last one stays.
    func canTurnOff(_ block: PanelBlock) -> Bool { block == .copies || on.subtracting([.copies]) != [block] }

    mutating func set(_ block: PanelBlock, _ isOn: Bool) {
        if isOn { on.insert(block) } else if canTurnOff(block) { on.remove(block) }
    }

    mutating func move(from: Int, to: Int) {
        guard order.indices.contains(from), order.indices.contains(to) else { return }
        order.insert(order.remove(at: from), at: to)
    }

    // MARK: Saved

    init() {}

    /// Blocks this version does not know are left out, new ones come last.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ standard: T) -> T { (try? values.decodeIfPresent(T.self, forKey: key)) ?? standard }
        var seen: Set<PanelBlock> = []
        let known = read(.order, [String]()).compactMap(PanelBlock.init).filter { seen.insert($0).inserted }
        order = known + PanelBlock.allCases.filter { !known.contains($0) }
        let kept = Set(read(.on, [String]()).compactMap(PanelBlock.init))
        if !kept.isSubset(of: [.copies]) { on = kept }
        hasHeader = read(.hasHeader, true)
        theme = read(.theme, String?.none)
    }
}
