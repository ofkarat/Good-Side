// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The chosen file, as it will be saved.
struct Stage: View {
    @ObservedObject var file: FileItem
    @ObservedObject var library: Library
    @ObservedObject var settings: Settings
    @ObservedObject var lens: Lens
    @ObservedObject var saver: Saver
    let playback: Playback
    /// On the page about blurring the covers can be moved, on the page about new versions the picture itself.
    let page: Page
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.deskCorner, style: .continuous), size = library.framing(of: file).size(of: file.size)
        VStack(spacing: Metrics.deskGap) {
            GeometryReader { area in
                let whole = Self.fit(size, into: area.size)
                ZStack {
                    switch file.phase {
                    case .opening: ProgressView().controlSize(.small)
                    case .broken: EmptyNote(symbol: "exclamationmark.triangle", title: L("macOS cannot open %@", file.name))
                    case .ready: picture(area.size, whole)
                    }
                }
                .frame(width: area.size.width, height: area.size.height)
                .onChange(of: [area.size, whole], initial: true) { lens.measure(area.size, whole) }
            }
            .padding(Metrics.deskMargin)
            .background(palette.desk.color, in: shape)
            .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
            underline
        }
    }

    /// The same room under every picture, whatever kind of file it is.
    private var underline: some View {
        HStack(spacing: Metrics.deskGap) {
            Group {
                if file.kind == .video, file.phase == .ready {
                    Timeline(file: file, library: library, saver: saver, playback: playback, page: page)
                } else if file.hasPages {
                    Pager(file: file).frame(maxWidth: .infinity)
                } else {
                    Text(verbatim: file.name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(palette.secondary.color).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
                }
            }
            HStack(spacing: 6) {
                OriginalButton(library: library).disabled(library.recipe(for: file).isEmpty)
                LensBar(lens: lens)
            }
            .disabled(file.phase != .ready)
        }
        .frame(height: Metrics.timeline)
    }

    private func picture(_ room: CGSize, _ whole: CGSize) -> some View {
        let isClose = lens.zoom > 1, place = isClose ? lens.frame : CGRect(x: ((room.width - whole.width) / 2).rounded(), y: ((room.height - whole.height) / 2).rounded(), width: whole.width, height: whole.height)
        let framing = library.framing(of: file), part = framing.part(of: file.size)
        return ZStack(alignment: .topLeading) {
            Group { if file.kind == .video { film } else { StillPicture(file: file, library: library, look: look, side: max(whole.width, whole.height) * lens.zoom) } }
                .frame(width: place.width, height: place.height)
                .background { if isClear { Checkers() } }
                .clipShape(RoundedRectangle(cornerRadius: isClose ? 0 : 4, style: .continuous))
                .shadow(color: .black.opacity(isClose ? 0 : 0.28), radius: 9, y: 3)
                .offset(x: place.minX, y: place.minY)
            if page == .blur, file.kind.canBeCovered { AreaLayer(file: file, library: library, playback: playback, place: place, map: FramingMap(framing, file.size), isShown: library.does(.blur) && !library.showsOriginal) }
            if page == .remix, part.width < 0.999 || part.height < 0.999 { FrameHand(file: file, library: library, framing: framing, place: place) }
        }
        .frame(width: room.width, height: room.height, alignment: .topLeading)
        .clipShape(StageClip(isClose: isClose))
        .background(LensFingers(lens: lens))
        // The left side of a picture is on the left in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Only a picture that is larger than its place has to be cut: the shadow of the others may reach beyond it.
    private struct StageClip: Shape {
        let isClose: Bool
        func path(in area: CGRect) -> Path { Path(roundedRect: isClose ? area : area.insetBy(dx: -30, dy: -30), cornerRadius: isClose ? 6 : 0) }
    }

    private var film: some View {
        PlayerSurface(player: playback.player)
            .onChange(of: look, initial: true) { playback.show(file, library.preview(of: file), library.reel(for: file)) }
            .onChange(of: file.position) { playback.follow(file.position) }
            .onDisappear { playback.close(file) }
            .accessibilityLabel(Text(verbatim: file.name))
    }

    /// A photo without anything behind it.
    private var isClear: Bool { file.kind == .photo && library.does(.ground) && settings.backdrop.kind == .clear && !library.showsOriginal }

    /// Everything the picture depends on: when it changes, the picture is painted anew.
    private var look: Look {
        func used<T>(_ deed: Deed, _ value: T) -> T? { library.does(deed) && deed.suits(file.kind) ? value : nil }
        return Look(veil: library.veil(for: file), backdrop: used(.ground, settings.backdrop), remix: used(.remix, settings.remix), middle: file.choice.middle, gif: used(.gif, settings.gif), cut: file.choice.cut,
                    mark: used(.mark, settings.mark), logo: library.logoNumber, page: file.kind == .video ? 0 : file.position, isOriginal: library.showsOriginal)
    }

    struct Look: Equatable {
        let veil: Veil
        let backdrop: Backdrop?
        let remix: Remix?
        let middle: CGPoint
        let gif: GIFPlan?
        let cut: Cut?
        let mark: Mark?
        let logo: Int
        let page: Double
        let isOriginal: Bool
    }

    /// As large as possible.
    static func fit(_ size: CGSize, into room: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0, room.width > 0, room.height > 0 else { return .zero }
        let share = min(room.width / size.width, room.height / size.height)
        return CGSize(width: (size.width * share).rounded(), height: (size.height * share).rounded())
    }

    /// A photo, a page or the beginning of a document.
    private struct StillPicture: View {
        @ObservedObject var file: FileItem
        let library: Library
        let look: Look
        let side: CGFloat
        @StateObject private var maker = PreviewMaker()
        @Environment(\.displayScale) private var scale

        var body: some View {
            ZStack {
                if let image = maker.image { Image(decorative: image, scale: scale).resizable().interpolation(.high) } else if let small = file.thumbnail { Image(nsImage: small).resizable() }
            }
            .onChange(of: Need(look: look, side: min((side * scale / 200).rounded(.up) * 200, FileItem.shown)), initial: true) { _, need in
                let source = file.pdf.map { PreviewMaker.Source.page($0, Int(file.position)) } ?? .picture(file)
                maker.show(.init(source: source, recipe: library.preview(of: file), time: file.position, side: need.side))
            }
            .onChange(of: maker.hasFront) { file.hasFront = maker.hasFront }
            .accessibilityElement()
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(Text(verbatim: file.name))
        }

        private struct Need: Equatable {
            let look: Look
            let side: CGFloat
        }
    }
}

/// Shows the file as it was, for as long as it is held.
private struct OriginalButton: View {
    let library: Library
    /// It lets go by itself, whatever ends the press.
    @GestureState private var isHeld = false
    @UIState private var isHovered = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Image(systemName: "circle.lefthalf.filled")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle((isHeld ? palette.accent : isEnabled ? palette.text : palette.secondary).color)
            .opacity(isEnabled ? 1 : 0.55)
            .frame(width: Metrics.zoom, height: Metrics.zoom)
            .background((isHeld ? palette.buttonPressed : isHovered && isEnabled ? palette.buttonHover : palette.button).color, in: Circle())
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).updating($isHeld) { _, held, _ in held = true }, including: isEnabled ? .all : .none)
            .onChange(of: isHeld) { library.showsOriginal = isHeld }
            .onDisappear { library.showsOriginal = false }
            .onHover { isHovered = $0 }
            .help(L("Hold it to see the file as it was"))
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: L("Hold it to see the file as it was")))
            .accessibilityAction { library.showsOriginal.toggle() }
    }
}

/// Where a picture is clear, this is seen through it.
private struct Checkers: View {
    var body: some View {
        Canvas { context, size in
            let side: CGFloat = 9
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            var gray = Path()
            for row in 0...Int(size.height / side) { for column in stride(from: row % 2, through: Int(size.width / side), by: 2) { gray.addRect(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side)) } }
            context.fill(gray, with: .color(Color(white: 0.8)))
        }
        .accessibilityHidden(true)
    }
}

/// Not all of the picture goes into the copy: the mouse moves it under its frame.
private struct FrameHand: View {
    @ObservedObject var file: FileItem
    let library: Library
    let framing: Framing
    /// Where the picture lies on the desk.
    let place: CGRect
    /// The middle of what is seen when the mouse has taken the picture.
    @UIState private var first: CGPoint?

    var body: some View {
        Color.clear
            .contentShape(Path(place))
            .gesture(DragGesture(minimumDistance: 1).onChanged { drag in
                let part = framing.part(of: file.size), start = first ?? CGPoint(x: part.midX, y: part.midY)
                if first == nil {
                    library.remember(file)
                    first = start
                }
                let across = drag.translation.width / max(place.width, 1) * part.width * (framing.isMirrored ? 1 : -1), down = -drag.translation.height / max(place.height, 1) * part.height
                // Where all of the picture is seen there is nothing to move.
                func inside(_ value: CGFloat, _ share: CGFloat) -> CGFloat { share >= 1 ? 0.5 : min(max(value, share / 2), 1 - share / 2) }
                file.choice.middle = CGPoint(x: inside(start.x + across, part.width), y: inside(start.y + down, part.height))
            }.onEnded { _ in first = nil })
            .onContinuousHover { phase in
                if case .active(let point) = phase { (place.contains(point) ? first == nil ? NSCursor.openHand : .closedHand : .arrow).set() } else { NSCursor.arrow.set() }
            }
            .accessibilityHidden(true)
    }
}

/// Which page of a document is shown.
private struct Pager: View {
    @ObservedObject var file: FileItem
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            step("chevron.backward", -1)
            Text(verbatim: L("Page %1$ld of %2$ld", Int(file.position) + 1, Int(file.length))).font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(palette.secondary.color).lineLimit(1).minimumScaleFactor(0.75).frame(minWidth: 96)
            step("chevron.forward", 1)
        }
    }

    private func step(_ symbol: String, _ count: Double) -> some View {
        Button { file.position = min(max(0, file.position + count), file.length - 1) } label: { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)) }
            .buttonStyle(RoundButtonStyle(size: Metrics.zoom))
            .disabled(file.position + count < 0 || file.position + count > file.length - 1)
            .accessibilityLabel(Text(verbatim: L("Page %1$ld of %2$ld", Int(file.position + count) + 1, Int(file.length))))
    }
}
