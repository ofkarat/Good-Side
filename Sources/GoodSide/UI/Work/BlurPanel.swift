// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// What to hide, how well, and the covers put by hand.
struct BlurPanel: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    let drawers: Drawers
    let playback: Playback

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.toolGap) {
            Part(title: L("What to hide")) {
                Card {
                    ChoiceTiles(choices: Scenario.allCases.map { ($0, $0.title) }, columns: Scenario.allCases.count, isChosen: { settings.parts == $0.parts }, choose: { settings.parts = $0.parts }) { FigureSign(parts: $0.parts) }.padding(.bottom, 5)
                    Details(drawers: drawers, drawer: .parts, title: L("One by one"), note: chosen) { SwitchGrid(switches: BodyPart.allCases.map(choice)) }
                    Divide().environment(\.bleed, Metrics.cardMargin).padding(.top, 5).padding(.bottom, 9)
                    FoundView(file: library.file, library: library)
                }
            }
            Part(title: L("How to hide it")) {
                Card {
                    Segments(label: L("Look"), choices: [(.fog, L("Fog")), (.pixels, L("Pixels")), (.solid, L("Color")), (.sticker, L("Sticker"))], selection: $settings.cover.kind).padding(.bottom, 9)
                    // What every kind needs most, all in the same room.
                    Group {
                        switch settings.cover.kind {
                        case .fog, .pixels: Segments(label: L("Strength"), choices: [(CoverStyle.Level.light, L("A little")), (.usual, L("Well")), (.strong, L("Completely"))], selection: Binding<CoverStyle.Level?>(get: { settings.cover.level }, set: { if let new = $0 { settings.cover.take(new) } }))
                        case .solid: ColorRow(color: $settings.cover.color, ready: [0x000000, 0xFFFFFF, 0xE9B99A, 0xF2B8E6, 0x7A50D6, 0xD0342C]) {}
                        case .sticker: StickerRow(sticker: $settings.cover.sticker)
                        }
                    }
                    .frame(height: Metrics.segments)
                    .padding(.bottom, 4)
                    Details(drawers: drawers, drawer: .cover, title: L("Fine tuning")) {
                        SliderRows(sliders: [ToolSlider(title: L("Strength"), value: $settings.cover.strength, range: 10...100)], others: names).disabled(settings.cover.kind == .solid || settings.cover.kind == .sticker).padding(.bottom, Metrics.sliderGap)
                        SliderRows(sliders: [ToolSlider(title: L("Soft edge"), value: $settings.cover.softness, range: 0...100)], others: names).disabled(settings.cover.kind == .sticker).padding(.bottom, Metrics.sliderGap)
                        SliderRows(sliders: [ToolSlider(title: L("Size"), value: $settings.cover.size, range: 40...200)], others: names)
                    }
                }
            }
            Part(title: L("By hand")) {
                Card { if let file = library.file, file.kind.canBeCovered { Covers(file: file, library: library, playback: playback) } else { NoCovers(library: library) } }
            }
        }
    }

    private var names: [String] { [L("Strength"), L("Soft edge"), L("Size")] }

    /// Everything that is hidden now, in words.
    private var chosen: String { settings.parts.isEmpty ? L("Nothing") : Fmt.list(BodyPart.allCases.filter(settings.parts.contains).map(\.title)) }

    /// What lies under the cover of the whole body needs no switch of its own then.
    private func choice(_ part: BodyPart) -> WordSwitch {
        let isUnder = settings.parts.contains(.torso) && BodyPart.inner.contains(part)
        return WordSwitch(title: part.title, isReady: !isUnder, help: isUnder ? L("The whole body is covered already") : "",
                          isOn: Binding(get: { isUnder || settings.parts.contains(part) }, set: { if $0 { settings.parts.insert(part) } else { settings.parts.remove(part) } }))
    }
}

/// What most people want to hide, at one click.
enum Scenario: CaseIterable {
    case face, intimate, body, all

    var parts: Set<BodyPart> {
        switch self {
        case .face: return [.face]
        case .intimate: return BodyPart.inner
        case .body: return [.torso]
        case .all: return [.face, .torso]
        }
    }

    var title: String {
        switch self {
        case .face: return L("Face")
        case .intimate: return L("Intimate")
        case .body: return L("Body")
        case .all: return L("All")
        }
    }
}

/// A small figure, and on it what will be covered.
private struct FigureSign: View {
    let parts: Set<BodyPart>
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Canvas { context, size in
            // Drawn on a field of 24 by 30.
            let share = size.height / 30
            context.translateBy(x: size.width / 2 - 12 * share, y: 0)
            context.scaleBy(x: share, y: share)
            var figure = Path(ellipseIn: CGRect(x: 8, y: 0.5, width: 8, height: 8.5))
            figure.addRoundedRect(in: CGRect(x: 4.5, y: 10, width: 15, height: 11), cornerSize: CGSize(width: 4.5, height: 4.5))
            figure.addRoundedRect(in: CGRect(x: 6.5, y: 16, width: 5.2, height: 13.5), cornerSize: CGSize(width: 2.6, height: 2.6))
            figure.addRoundedRect(in: CGRect(x: 12.3, y: 16, width: 5.2, height: 13.5), cornerSize: CGSize(width: 2.6, height: 2.6))
            context.fill(figure, with: .color(palette.text.color.opacity(0.32)))
            var covers = Path()
            if parts.contains(.face) { covers.addEllipse(in: CGRect(x: 6.6, y: -0.4, width: 10.8, height: 10.4)) }
            if parts.contains(.torso) { covers.addRoundedRect(in: CGRect(x: 3.4, y: 10.6, width: 17.2, height: 12), cornerSize: CGSize(width: 5, height: 5)) }
            if parts.contains(.breasts) {
                covers.addEllipse(in: CGRect(x: 6.1, y: 11.4, width: 5.6, height: 5))
                covers.addEllipse(in: CGRect(x: 12.3, y: 11.4, width: 5.6, height: 5))
            }
            if parts.contains(.genitals) { covers.addEllipse(in: CGRect(x: 9.2, y: 18, width: 5.6, height: 5)) }
            context.fill(covers, with: .color((isEnabled ? palette.accent : palette.secondary).color))
        }
        .frame(width: 24)
        .accessibilityHidden(true)
    }
}

/// A few signs to stick on, and a place for any other.
private struct StickerRow: View {
    @Binding var sticker: String
    @FocusState private var isWriting: Bool
    @Environment(\.palette) private var palette
    private static let ready = ["❤️", "🔥", "⭐️", "🌸", "🙈", "😈", "💋"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.ready, id: \.self) { sign in
                Button { sticker = sign } label: { Text(verbatim: sign).font(.system(size: 17)).frame(width: 28, height: Metrics.toolLine).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .overlay { if sticker == sign { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.accent.color, lineWidth: 2) } }
                    .accessibilityLabel(Text(verbatim: sign))
                    .accessibilityAddTraits(sticker == sign ? .isSelected : [])
                Spacer(minLength: 2)
            }
            own
        }
        .frame(height: Metrics.toolLine)
    }

    /// Whatever is written there last. A click opens the list of all signs.
    private var own: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous), isOwn = !Self.ready.contains(sticker)
        return ZStack {
            TextField(text: Binding(get: { isOwn ? sticker : "" }, set: { new in if let last = new.trimmingCharacters(in: .whitespacesAndNewlines).last { sticker = String(last) } }), prompt: Text(verbatim: " ")) { Text(verbatim: L("Any other sign")) }
                .textFieldStyle(.plain)
                .font(.system(size: 17))
                .multilineTextAlignment(.center)
                .focused($isWriting)
            if !isOwn { Image(systemName: "plus").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.secondary.color).allowsHitTesting(false) }
        }
        .frame(width: 32, height: Metrics.toolLine)
        .background(palette.field.color, in: shape)
        .overlay(shape.strokeBorder(isOwn ? palette.accent.color : palette.line.color, lineWidth: isOwn ? 2 : 1))
        .contentShape(shape)
        .onTapGesture {
            isWriting = true
            DispatchQueue.main.async { NSApp.orderFrontCharacterPalette(nil) }
        }
        .help(L("Any other sign"))
    }
}

extension BodyPart {
    var title: String {
        switch self {
        case .face: return L("Faces")
        case .eyes: return L("Eyes")
        case .torso: return L("Whole body")
        case .breasts: return L("Breasts")
        case .genitals: return L("Genitals")
        case .buttocks: return L("Buttocks")
        case .feet: return L("Feet")
        case .text: return L("Text")
        }
    }
}

// MARK: - What was found

/// How the search goes and what it has found. It takes the same room in any case.
private struct FoundView: View {
    let file: FileItem?
    let library: Library

    var body: some View {
        Group { if let file { Found(file: file, library: library) } else { FoundText(L("I look through every file by myself. What I find is shown here")) } }
            .frame(height: Metrics.foundText + Metrics.foundRow, alignment: .top)
    }

    private struct FoundText: View {
        let text: String
        var lines = 4
        @Environment(\.palette) private var palette

        init(_ text: String, lines: Int = 4) { (self.text, self.lines) = (text, lines) }

        var body: some View {
            Text(verbatim: text).font(.system(size: 12)).foregroundStyle(palette.secondary.color).lineLimit(lines).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct Found: View {
        @ObservedObject var file: FileItem
        @ObservedObject var library: Library
        @Environment(\.palette) private var palette

        private var shown: [Track] { file.tracks.filter { library.settings.parts.contains($0.part) } }

        var body: some View {
            if !file.kind.canBeCovered {
                FoundText(L("In this file I can only write a watermark. To cover something, save it as a PDF first."))
            } else if case .running(let share) = file.search {
                VStack(alignment: .leading, spacing: 0) {
                    FoundText(L("Looking…"), lines: 1)
                    ProgressLine(share: share).padding(.top, 9)
                    Spacer(minLength: 0)
                    if !shown.isEmpty { circles }
                }
            } else if file.search == .failed {
                FoundText(L("macOS cannot read the file"))
            } else if file.search == .done, !library.settings.parts.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    FoundText(words, lines: shown.isEmpty ? 4 : 2)
                    Spacer(minLength: 0)
                    if !shown.isEmpty { circles }
                }
            } else {
                FoundText(L("Switch on what has to go. I will find it by myself"))
            }
        }

        private var words: String {
            if library.isUnsure(file), let doubt = library.doubt(about: file) { return doubt }
            return shown.isEmpty ? L("Found nothing here. If you see more than I do, cover it by hand") : L("Found: %ld. A click leaves it uncovered", shown.count)
        }

        private var circles: some View {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 7) { ForEach(shown) { circle($0) } }
            }
            .scrollIndicators(.never)
            .frame(height: Metrics.foundRow)
        }

        private func circle(_ track: Track) -> some View {
            let isSpared = file.choice.spared.contains(track.id)
            return Button { library.spare(track, !isSpared, in: file) } label: {
                ZStack {
                    palette.field.color
                    if let image = file.faces[track.id] { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
                }
                .frame(width: Metrics.found, height: Metrics.found)
                .clipShape(Circle())
                .opacity(isSpared ? 0.45 : 1)
                .overlay(Circle().strokeBorder(isSpared ? palette.line.color : palette.accent.color, lineWidth: 2))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: isSpared ? "eye" : "eye.slash").font(.system(size: 7.5, weight: .bold)).foregroundStyle(.white).frame(width: 15, height: 15).background(.black.opacity(0.65), in: Circle())
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                if file.kind != .photo { Button { file.position = track.best.time } label: { Text(verbatim: L("Show")) } }
                Button { library.adopt(track, in: file) } label: { Text(verbatim: L("Change by hand")) }
            }
            .help(track.part.title)
            .accessibilityLabel(Text(verbatim: track.part.title))
            .accessibilityAddTraits(isSpared ? [] : .isSelected)
        }
    }
}

// MARK: - Covers put by hand

/// Three covers to put on the picture, and what a cover can do in a video. All four words have one size.
private struct HandTiles<Last: View>: View {
    let library: Library
    @ViewBuilder let last: () -> Last

    var body: some View {
        HStack(spacing: Metrics.gap) {
            adding("circle", L("Oval"), .oval)
            adding("rectangle", L("Box"), .box)
            adding("rectangle.inset.filled", L("Everything"), .whole)
            last()
        }
        .disabled(library.file.map { $0.phase != .ready || !$0.kind.canBeCovered } ?? true)
        .padding(.bottom, 9)
    }

    private func adding(_ symbol: String, _ title: String, _ shape: CoverShape) -> some View {
        HandTile(symbol: symbol, title: title) {
            if shape != .whole { library.shape = shape }
            library.addArea(shape)
        }
    }
}

private struct HandTile: View {
    let symbol: String
    let title: String
    var isMain = false
    /// Being done: how far it is, instead of the sign.
    var share: Double?
    let action: () -> Void

    var body: some View {
        let room = (Metrics.toolWidth - 3 * Metrics.gap) / 4 - 2 * TileButtonStyle.edge
        let scale = Fit.scale([L("Oval"), L("Box"), L("Everything"), L("Follow"), L("Stop")].map { Fit.width($0, 11.5, .medium) }, in: room)
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    if let share {
                        Circle().trim(from: 0, to: max(0.04, share)).stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 13, height: 13)
                    } else {
                        Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                    }
                }
                .frame(height: 16)
                Text(verbatim: title).font(.system(size: 11.5 * scale, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(TileButtonStyle(isMain: isMain))
        .accessibilityLabel(Text(verbatim: title))
    }
}

private struct HandHint: View {
    @Environment(\.palette) private var palette
    var body: some View {
        Text(verbatim: L("Or draw right on the picture with the mouse")).font(.system(size: 12)).foregroundStyle(palette.secondary.color).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: Metrics.chip.height, alignment: .leading)
    }
}

/// No file, or one that can only be written on: the same things in the same places.
private struct NoCovers: View {
    let library: Library
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HandTiles(library: library) { HandTile(symbol: "scope", title: L("Follow")) {} }
            HandHint()
        }
    }
}

private struct Covers: View {
    @ObservedObject var file: FileItem
    @ObservedObject var library: Library
    let playback: Playback
    @Environment(\.palette) private var palette

    private var chosen: Area? { file.choice.areas.first { $0.id == library.chosenArea } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HandTiles(library: library) { follow }
            HStack(spacing: Metrics.signGap) {
                if file.choice.areas.isEmpty { HandHint() } else { chips }
                RowSign(symbol: chosen?.isOn ?? true ? "eye.slash" : "eye", title: chosen?.isOn ?? true ? L("Switch the cover off") : L("Switch the cover on"), isReady: chosen != nil) { change { $0.isOn.toggle() } }
                RowSign(symbol: "trash", title: L("Delete"), isReady: chosen != nil) { if let chosen { library.removeArea(chosen.id) } }
            }
            // This comes last, so nothing moves when a photo is followed by a video.
            if file.kind == .video { times.padding(.top, Metrics.gap) }
        }
    }

    /// In a video a cover can go along with what it covers.
    @ViewBuilder private var follow: some View {
        if let share = file.following {
            HandTile(symbol: "scope", title: L("Stop"), share: share) { library.stopFollowing() }
        } else {
            HandTile(symbol: "scope", title: L("Follow"), isMain: true) { if let chosen { library.follow(chosen.id) } }
                .disabled(file.kind != .video || chosen == nil || chosen?.shape == .whole)
                .help(L("In a video: put the cover over something, and it will go along with it"))
        }
    }

    private var chips: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Metrics.signGap) { ForEach(Array(file.choice.areas.enumerated()), id: \.element.id) { number, area in chip(number, area).id(area.id) } }
            }
            .scrollIndicators(.never)
            .frame(height: Metrics.chip.height)
            .onChange(of: library.chosenArea) { withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(library.chosenArea) } }
        }
    }

    private func chip(_ number: Int, _ area: Area) -> some View {
        let isChosen = library.chosenArea == area.id, shape = RoundedRectangle(cornerRadius: Metrics.fieldCorner, style: .continuous)
        return Button { library.chosenArea = isChosen ? nil : area.id } label: {
            HStack(spacing: 4) {
                Image(systemName: area.shape == .oval ? "circle" : area.shape == .whole ? "rectangle.inset.filled" : "rectangle").font(.system(size: 9.5, weight: .semibold))
                Text(verbatim: String(number + 1)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
            }
            .foregroundStyle((isChosen ? palette.onText : palette.text).color)
            .opacity(area.isOn ? 1 : 0.5)
            .frame(width: Metrics.chip.width, height: Metrics.chip.height)
            .background { if isChosen { shape.fill(palette.onFill) } else { shape.fill(palette.button.color) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: L("Cover %ld", number + 1)))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// It need not be there from the beginning to the end: the line under the video shows for how long it is.
    private var times: some View {
        let isReady = chosen != nil && file.following == nil
        return ButtonRow(buttons: [
            Push(title: L("From here"), isReady: isReady) { change { $0.start = file.position; if let end = $0.end, end <= file.position { $0.end = nil } } },
            Push(title: L("Up to here"), isReady: isReady) { change { $0.end = file.position; if let start = $0.start, start >= file.position { $0.start = nil } } },
            Push(title: L("All the time"), isReady: isReady && (chosen?.start != nil || chosen?.end != nil)) { change { ($0.start, $0.end) = (nil, nil) } },
        ])
    }

    private func change(_ change: @escaping (inout Area) -> Void) {
        guard let chosen else { return }
        library.remember(file)
        library.change(chosen.id, in: file, change)
    }
}
