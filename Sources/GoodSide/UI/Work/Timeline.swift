// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The line under a video: where it stands, where something is covered, and which part of it is used.
struct Timeline: View {
    @ObservedObject var file: FileItem
    @ObservedObject var library: Library
    @ObservedObject var saver: Saver
    @ObservedObject var playback: Playback
    let page: Page
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            Button { playback.toggle() } label: { Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 13, weight: .medium)) }
                .buttonStyle(RoundButtonStyle(size: Metrics.zoom))
                .accessibilityLabel(Text(verbatim: playback.isPlaying ? L("Pause") : L("Play")))
            time(file.position)
            Group { if let deed = page.deed, deed == .remix || deed == .gif { CutLine(file: file, library: library, playback: playback, deed: deed) } else { line } }
                .focusable()
                .onMoveCommand { move in
                    if move == .left { playback.step(-1) } else if move == .right { playback.step(1) }
                }
                .accessibilityRepresentation {
                    Slider(value: Binding(get: { file.position }, set: { playback.seek(to: $0) }), in: 0...max(file.length, 0.01)) { Text(verbatim: file.name) }
                }
            time(file.length)
            Button { playback.pause(); saver.saveFrame(of: file) } label: { Image(systemName: "camera").font(.system(size: 12, weight: .medium)) }
                .buttonStyle(RoundButtonStyle(size: Metrics.zoom))
                .disabled(saver.isBusy)
                .help(L("Save this frame as a photo"))
                .accessibilityLabel(Text(verbatim: L("Save this frame as a photo")))
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func time(_ seconds: Double) -> some View {
        Text(verbatim: Fmt.clock(seconds)).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(palette.secondary.color).frame(minWidth: 34)
    }

    private var line: some View {
        GeometryReader { area in
            let width = area.size.width, length = max(file.length, 0.01), veil = library.veil(for: file), cut = library.does(.remix) || library.does(.gif) ? file.choice.cut : nil
            let place = { (time: Double) -> CGFloat in width * CGFloat(min(max(time / length, 0), 1)) }
            ZStack(alignment: .leading) {
                Capsule().fill(palette.switchOff.color).frame(height: 14)
                // Above what was found, below what the user has covered.
                Canvas { context, size in
                    func bar(_ start: Double, _ end: Double, _ y: CGFloat, _ height: CGFloat, _ color: Color) {
                        let from = place(start), to = max(place(end), from + 3)
                        context.fill(Path(roundedRect: CGRect(x: from, y: y, width: to - from, height: height), cornerRadius: height / 2), with: .color(color))
                    }
                    for track in veil.tracks where veil.isCovered(track) { bar(track.start, track.end, size.height / 2 - 5, 4, palette.accent.color.opacity(0.75)) }
                    for area in veil.areas where area.isOn { bar(area.start ?? 0, area.end ?? length, size.height / 2 + 1, 4, area.id == library.chosenArea ? palette.text.color : palette.accent.color) }
                    // What does not go into the copy.
                    if let cut {
                        for (from, to) in [(0, place(cut.start)), (place(cut.end), size.width)] where to > from { context.fill(Path(CGRect(x: from, y: 0, width: to - from, height: size.height)), with: .color(palette.window[0].color.opacity(0.72))) }
                    }
                }
                .clipShape(Capsule().inset(by: 1))
                .frame(height: 14)
                PlayHead(height: 26).offset(x: place(file.position) - PlayHead.width / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                playback.pause()
                playback.seek(to: Double(drag.location.x / max(width, 1)) * length)
            })
        }
    }
}

/// The moment that is shown.
private struct PlayHead: View {
    static let width: CGFloat = 5
    let height: CGFloat
    var body: some View { Capsule().fill(.white).frame(width: Self.width, height: height).shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.5).allowsHitTesting(false) }
}

/// The video as a row of small pictures, with a handle at the beginning and one at the end of what is used.
private struct CutLine: View {
    @ObservedObject var file: FileItem
    let library: Library
    let playback: Playback
    let deed: Deed
    @UIState private var hold: Hold?
    @Environment(\.palette) private var palette

    /// What the mouse has taken.
    private enum Hold { case start, end, head }
    /// The width of a handle. Both stand outside of what is used, so that they hide nothing of it.
    private static let edge: CGFloat = 11

    var body: some View {
        GeometryReader { area in
            let height = area.size.height, room = max(1, area.size.width - 2 * Self.edge), length = max(file.length, 0.01), cut = file.choice.cut ?? Cut(start: 0, end: length)
            let place = { (time: Double) -> CGFloat in Self.edge + room * CGFloat(min(max(time / length, 0), 1)) }
            let from = place(cut.start), to = max(place(cut.end), from + 1), isOn = library.does(deed)
            ZStack(alignment: .leading) {
                pictures(room, height).padding(.horizontal, Self.edge)
                shade(Self.edge, from, height)
                shade(to, area.size.width - Self.edge, height)
                CutFrame(edge: Self.edge).fill(isOn ? AnyShapeStyle(palette.onFill) : AnyShapeStyle(palette.switchOff.color), style: FillStyle(eoFill: true)).frame(width: to - from + 2 * Self.edge, height: height).offset(x: from - Self.edge)
                grip("chevron.compact.left", isOn).offset(x: from - Self.edge)
                grip("chevron.compact.right", isOn).offset(x: to)
                PlayHead(height: height).offset(x: place(file.position) - PlayHead.width / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let time = Double((drag.location.x - Self.edge) / room) * length
                if hold == nil {
                    playback.pause()
                    hold = drag.startLocation.x < from && drag.startLocation.x > from - 2 * Self.edge ? .start : drag.startLocation.x > to && drag.startLocation.x < to + 2 * Self.edge ? .end : .head
                    if hold != .head { library.remember(file) }
                }
                pull(time, cut)
            }.onEnded { _ in hold = nil })
        }
        .task(id: file.id) { await file.showStrip() }
    }

    /// The picture goes along with the handle: it shows where the piece begins or ends.
    private func pull(_ time: Double, _ cut: Cut) {
        switch hold {
        case .start:
            library.cut(file, min(max(0, time), cut.end - Cut.least), cut.end, deed)
            playback.seek(to: file.choice.cut?.start ?? 0)
        case .end:
            library.cut(file, cut.start, max(min(file.length, time), cut.start + Cut.least), deed)
            playback.seek(to: (file.choice.cut?.end ?? file.length) - 0.03)
        case .head, nil: playback.seek(to: time)
        }
    }

    private func pictures(_ room: CGFloat, _ height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(file.strip.indices, id: \.self) { number in
                Image(decorative: file.strip[number], scale: 2).resizable().aspectRatio(contentMode: .fill).frame(width: room / CGFloat(max(1, file.strip.count)), height: height).clipped()
            }
        }
        .frame(width: room, height: height)
        .background(palette.switchOff.color)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }

    @ViewBuilder private func shade(_ from: CGFloat, _ to: CGFloat, _ height: CGFloat) -> some View {
        if to > from { palette.window[0].color.opacity(0.7).frame(width: to - from, height: height).offset(x: from) }
    }

    private func grip(_ symbol: String, _ isOn: Bool) -> some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle((isOn ? palette.onText : palette.text).color).frame(width: Self.edge).allowsHitTesting(false)
    }

    /// Two handles and the lines between them.
    private struct CutFrame: Shape {
        let edge: CGFloat
        func path(in area: CGRect) -> Path {
            var path = Path(roundedRect: area, cornerRadius: 6, style: .continuous)
            path.addRect(area.insetBy(dx: edge, dy: 2))
            return path
        }
    }
}
