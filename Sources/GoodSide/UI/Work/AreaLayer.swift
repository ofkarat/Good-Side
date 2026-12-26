// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The covers as things to take hold of. It is as large as the desk: a picture that is looked at closely is larger.
struct AreaLayer: View {
    @ObservedObject var file: FileItem
    @ObservedObject var library: Library
    let playback: Playback
    /// Where the picture lies on the desk.
    let place: CGRect
    /// The picture may be mirrored, turned or cut: the covers belong to the file as it is.
    let map: FramingMap
    let isShown: Bool
    @UIState private var hold: Hold?
    /// The way of the mouse has changed something already.
    @UIState private var isChanging = false
    @UIState private var pointer: CGPoint?
    @Environment(\.palette) private var palette

    /// What the mouse has taken.
    private enum Hold: Equatable {
        /// The whole area; the middle was this far from the pointer.
        case area(Area.ID, CGSize)
        /// A corner; the opposite one stays where it is.
        case corner(Area.ID, CGPoint)
        /// Something found: a click leaves it uncovered, or covers it again.
        case found(Track)
        /// Nothing yet: a new area begins here.
        case empty(CGPoint)
    }

    private static let reach: CGFloat = 11

    var body: some View {
        let size = place.size
        Canvas { context, _ in
            guard isShown else { return }
            var own = context
            own.translateBy(x: place.minX, y: place.minY)
            draw(own, size)
        }
        .contentShape(Path(place.insetBy(dx: -Self.reach, dy: -Self.reach)))
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag(from: own($0.startLocation), to: own($0.location), size) }
            .onEnded { release(at: own($0.location), from: own($0.startLocation), size) })
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                pointer = own(point)
                cursor(own(point), size).set()
            case .ended:
                pointer = nil
                NSCursor.arrow.set()
            }
        }
        .accessibilityHidden(true)
    }

    /// From a point of the desk to the same point of the picture.
    private func own(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - place.minX, y: point.y - place.minY) }

    private var now: Double { file.position }
    private var shown: [Area] { file.choice.areas.filter { $0.isOn && $0.shape != .whole && $0.isShown(at: now) } }

    // MARK: Places

    /// The outline of a place in points of the view.
    private func outline(_ own: Spot, _ shape: CoverShape, _ size: CGSize) -> Path {
        let spot = map.seen(own)
        let width = spot.width * size.width, height = spot.height * size.height, box = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let path = shape == .oval || shape == .figure ? Path(ellipseIn: box) : Path(roundedRect: box, cornerRadius: min(width, height) * (shape == .bar ? 0.22 : 0.06))
        return path.applying(CGAffineTransform(translationX: spot.x * size.width, y: spot.y * size.height).rotated(by: spot.turn * .pi / 180))
    }

    private func corners(_ own: Spot, _ size: CGSize) -> [CGPoint] {
        let spot = map.seen(own)
        let way = CGAffineTransform(translationX: spot.x * size.width, y: spot.y * size.height).rotated(by: spot.turn * .pi / 180), x = spot.width * size.width / 2, y = spot.height * size.height / 2
        return [CGPoint(x: -x, y: -y), CGPoint(x: x, y: -y), CGPoint(x: x, y: y), CGPoint(x: -x, y: y)].map { $0.applying(way) }
    }

    /// What lies under the pointer.
    private func target(_ point: CGPoint, _ size: CGSize) -> Hold {
        if let own = shown.first(where: { $0.id == library.chosenArea }), let spot = own.spot(at: now) {
            let corners = corners(spot, size)
            if let near = corners.firstIndex(where: { hypot($0.x - point.x, $0.y - point.y) < Self.reach }) { return .corner(own.id, corners[(near + 2) % 4]) }
        }
        for own in shown.reversed() {
            if let spot = own.spot(at: now), outline(spot, own.shape, size).contains(point) {
                let seen = map.seen(spot)
                return .area(own.id, CGSize(width: seen.x * size.width - point.x, height: seen.y * size.height - point.y))
            }
        }
        // The eyes lie on the face, so the smaller things come first.
        for (track, spot) in found.reversed() where outline(spot, track.part.shape, size).contains(point) { return .found(track) }
        return .empty(point)
    }

    /// Everything found that is looked for now, with its cover's place.
    private var found: [(Track, Spot)] {
        file.tracks.filter { library.settings.parts.contains($0.part) }.sorted { $0.part.room > $1.part.room }.compactMap { track in
            let room = track.part.room * library.settings.cover.size / 100
            return track.spot(at: now).map { (track, $0.scaled(room, room)) }
        }
    }

    private func cursor(_ point: CGPoint, _ size: CGSize) -> NSCursor {
        guard isShown else { return .crosshair }
        switch target(point, size) {
        case .area: return hold == nil ? .openHand : .closedHand
        case .found: return .pointingHand
        case .corner, .empty: return .crosshair
        }
    }

    // MARK: The mouse

    private func drag(from start: CGPoint, to point: CGPoint, _ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let moved = hypot(point.x - start.x, point.y - start.y)
        if hold == nil {
            playback.pause()
            let target = isShown ? target(start, size) : .empty(start)
            hold = target
            if case .area(let id, _) = target { library.chosenArea = id }
        }
        guard moved > 3, let hold else { return }
        switch hold {
        case .area(let id, let far):
            begin()
            library.change(id, in: file) { area in
                guard var spot = area.moments.spot(at: now).map(map.seen) else { return }
                spot.x = Double(min(max((point.x + far.width) / size.width, 0), 1))
                spot.y = Double(min(max((point.y + far.height) / size.height, 0), 1))
                area.put(map.kept(spot), at: now)
            }
        case .corner(let id, let opposite):
            begin()
            library.change(id, in: file) { area in
                guard let old = area.moments.spot(at: now) else { return }
                area.put(map.kept(Self.stretched(map.seen(old), from: opposite, to: point, size)), at: now)
            }
        case .empty(let corner): grow(from: corner, to: point, size)
        // A click is meant for what was found, a way of the mouse for a cover of one's own.
        case .found: if moved > 6 { grow(from: start, to: point, size) }
        }
    }

    /// A new cover under the pointer.
    private func grow(from corner: CGPoint, to point: CGPoint, _ size: CGSize) {
        library.addArea(library.shape, map.kept(Self.stretched(Spot(x: 0, y: 0, width: 0, height: 0), from: corner, to: point, size)))
        isChanging = true
        if let id = library.chosenArea { hold = .corner(id, corner) }
    }

    /// One step to take back for the whole way of the mouse.
    private func begin() {
        guard !isChanging else { return }
        isChanging = true
        library.remember(file)
    }

    private func release(at point: CGPoint, from start: CGPoint, _ size: CGSize) {
        if case .found(let track) = hold, hypot(point.x - start.x, point.y - start.y) < 6 {
            library.spare(track, !file.choice.spared.contains(track.id), in: file)
        } else if case .empty = hold {
            library.chosenArea = nil
        }
        hold = nil
        isChanging = false
    }

    /// The place between two opposite corners, with the turn it had.
    static func stretched(_ old: Spot, from fixed: CGPoint, to point: CGPoint, _ size: CGSize) -> Spot {
        let turn = CGFloat(old.turn * .pi / 180), x = point.x - fixed.x, y = point.y - fixed.y
        var width = abs(x * cos(turn) + y * sin(turn)), height = abs(y * cos(turn) - x * sin(turn))
        width = max(width, 8)
        height = max(height, 8)
        return Spot(x: Double((fixed.x + x / 2) / size.width), y: Double((fixed.y + y / 2) / size.height), width: Double(width / size.width), height: Double(height / size.height), turn: old.turn)
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        for (track, spot) in found {
            let path = outline(spot, track.part.shape, size), isSpared = file.choice.spared.contains(track.id), isUnder = pointer.map { path.contains($0) } ?? false
            guard isSpared || isUnder else { continue }
            // Dark under light: it is seen on any picture.
            context.stroke(path, with: .color(.black.opacity(0.45)), lineWidth: 2.5)
            context.stroke(path, with: .color(.white.opacity(isUnder ? 1 : 0.8)), style: StrokeStyle(lineWidth: 1.2, dash: isSpared ? [5, 4] : []))
        }
        for area in shown {
            guard let spot = area.spot(at: now) else { continue }
            let path = outline(spot, area.shape, size), isChosen = area.id == library.chosenArea
            context.stroke(path, with: .color(.black.opacity(0.45)), lineWidth: isChosen ? 4 : 2.5)
            context.stroke(path, with: .color(isChosen ? palette.on[0].color : .white.opacity(0.9)), lineWidth: isChosen ? 2 : 1.2)
            guard isChosen else { continue }
            for corner in corners(spot, size) {
                let knob = Path(ellipseIn: CGRect(x: corner.x - 5, y: corner.y - 5, width: 10, height: 10))
                context.fill(knob, with: .color(.white))
                context.stroke(knob, with: .color(.black.opacity(0.55)), lineWidth: 1)
            }
        }
    }
}
