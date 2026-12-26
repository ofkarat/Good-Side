// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI

/// How closely the picture is looked at, and which part of it. For covers that have to be exact.
@MainActor
final class Lens: ObservableObject {
    /// 1: the whole picture is seen.
    @Published private(set) var zoom: CGFloat = 1
    /// The point of the picture in the middle of its place, as shares of the picture.
    @Published private(set) var middle = CGPoint(x: 0.5, y: 0.5)

    static let steps: [CGFloat] = [1, 1.5, 2, 3, 4, 6, 8]

    /// The place for the picture, and the picture when all of it is seen there.
    private var room = CGSize.zero, whole = CGSize.zero

    var canGoIn: Bool { zoom < Self.steps.last! - 0.01 }
    var canGoOut: Bool { zoom > 1.01 }

    func measure(_ room: CGSize, _ whole: CGSize) {
        guard room != self.room || whole != self.whole else { return }
        (self.room, self.whole) = (room, whole)
        if zoom > 1 { settle(middle, zoom) }
    }

    func reset() { settle(CGPoint(x: 0.5, y: 0.5), 1) }

    /// The next step closer or farther away.
    func step(_ way: Int) {
        let next = way > 0 ? Self.steps.first { $0 > zoom + 0.01 } : Self.steps.last { $0 < zoom - 0.01 }
        if let next { go(to: next, at: .zero) }
    }

    /// "point": what stays where it is, counted from the middle of the place.
    func go(to new: CGFloat, at point: CGPoint) {
        guard whole.width > 0, whole.height > 0 else { return }
        let new = min(max(new, 1), Self.steps.last!)
        let still = CGPoint(x: middle.x + point.x / (whole.width * zoom), y: middle.y + point.y / (whole.height * zoom))
        settle(CGPoint(x: still.x - point.x / (whole.width * new), y: still.y - point.y / (whole.height * new)), new)
    }

    /// The picture goes along with the fingers.
    func move(_ across: CGFloat, _ down: CGFloat) {
        guard zoom > 1, whole.width > 0, whole.height > 0 else { return }
        settle(CGPoint(x: middle.x - across / (whole.width * zoom), y: middle.y - down / (whole.height * zoom)), zoom)
    }

    /// No empty place is shown beside a picture that is larger than its place.
    private func settle(_ point: CGPoint, _ new: CGFloat) {
        func inside(_ value: CGFloat, _ room: CGFloat, _ size: CGFloat) -> CGFloat {
            guard size > room, size > 0 else { return 0.5 }
            let edge = room / size / 2
            return min(max(value, edge), 1 - edge)
        }
        let place = CGPoint(x: inside(point.x, room.width, whole.width * new), y: inside(point.y, room.height, whole.height * new))
        if new != zoom { zoom = new }
        if place != middle { middle = place }
    }

    /// Where the picture lies in its place.
    var frame: CGRect {
        let size = CGSize(width: whole.width * zoom, height: whole.height * zoom)
        return CGRect(x: room.width / 2 - middle.x * size.width, y: room.height / 2 - middle.y * size.height, width: size.width, height: size.height)
    }
}

/// Two fingers on the trackpad and the wheel of the mouse, over the picture only.
struct LensFingers: NSViewRepresentable {
    let lens: Lens

    func makeNSView(context: Context) -> Pad { Pad(lens) }
    func updateNSView(_ view: Pad, context: Context) {}

    final class Pad: NSView {
        private let lens: Lens
        private var monitor: Any?

        init(_ lens: Lens) {
            self.lens = lens
            super.init(frame: .zero)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify, .smartMagnify]) { [weak self] event in
                MainActor.assumeIsolated { self?.take(event) ?? false } ? nil : event
            }
        }

        /// True: the event has been used.
        private func take(_ event: NSEvent) -> Bool {
            guard let window, event.window === window, window.attachedSheet == nil else { return false }
            let place = convert(event.locationInWindow, from: nil)
            guard bounds.contains(place) else { return false }
            // Counted from the middle, downwards.
            let point = CGPoint(x: place.x - bounds.midX, y: isFlipped ? place.y - bounds.midY : bounds.midY - place.y)
            switch event.type {
            case .magnify: lens.go(to: lens.zoom * (1 + event.magnification), at: point)
            case .smartMagnify: lens.go(to: lens.canGoOut ? 1 : 2.5, at: point)
            default:
                // A wheel turns in clicks, fingers move in points.
                let share: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
                if event.modifierFlags.contains(.command) {
                    lens.go(to: lens.zoom * exp(event.scrollingDeltaY * share * 0.008), at: point)
                } else {
                    guard lens.canGoOut else { return false }
                    lens.move(event.scrollingDeltaX * share, event.scrollingDeltaY * share)
                }
            }
            return true
        }
    }
}

/// Closer, farther away, and how close it is now. A click on the number shows the whole picture again.
struct LensBar: View {
    @ObservedObject var lens: Lens

    var body: some View {
        HStack(spacing: 2) {
            sign("minus", L("Zoom Out"), lens.canGoOut) { lens.step(-1) }
            Button { lens.reset() } label: { Text(verbatim: Fmt.percent(Int((lens.zoom * 100).rounded()))).font(.system(size: 12, weight: .medium)).monospacedDigit().frame(width: Metrics.zoomValue, height: Metrics.zoom) }
                .buttonStyle(WordButtonStyle(tone: \.secondary))
                .disabled(!lens.canGoOut)
                .help(L("Whole Picture"))
                .accessibilityLabel(Text(verbatim: L("Whole Picture")))
            sign("plus", L("Zoom In"), lens.canGoIn) { lens.step(1) }
        }
    }

    private func sign(_ symbol: String, _ title: String, _ isReady: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 11.5, weight: .semibold)) }
            .buttonStyle(RoundButtonStyle(size: Metrics.zoom))
            .disabled(!isReady)
            .help(title)
            .accessibilityLabel(Text(verbatim: title))
    }
}
