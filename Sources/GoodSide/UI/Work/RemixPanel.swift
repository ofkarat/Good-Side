// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// A new version of an old photo or video: another frame, another look, another length, and nothing written down about it.
struct RemixPanel: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @ObservedObject var drawers: Drawers

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.toolGap) {
            Card {
                PushButton(push: Push(symbol: "dice", title: L("Surprise me"), help: L("Another effect, a mirror and a little closer: different every time")) { settings.remix.shuffle() })
                ToolSwitch(title: L("Erase the metadata: place, date, camera"), isOn: $settings.options.removesInfo).padding(.top, 8)
            }
            Segments(label: L("Remix"), choices: Drawers.RemixPart.allCases.map { ($0, $0.title) }, selection: $drawers.remix)
            switch drawers.remix {
            case .frame: frame
            case .effect: effects
            case .color: Card { SliderRows(sliders: tuning) }
            case .video: video
            }
        }
    }

    private var frame: some View {
        Card {
            shapes.padding(.bottom, Metrics.gap)
            ToolNote(L("Margins instead of cutting"), lines: 1).padding(.bottom, 5)
            Segments(label: L("Margins instead of cutting"), choices: Framing.Margin.allCases.map { ($0, $0.title) }, selection: $settings.remix.framing.margin).disabled(settings.remix.framing.shape == .own).padding(.bottom, 9)
            ToolNote(L("The shorter side, in pixels"), lines: 1).padding(.bottom, 5)
            Segments(label: L("The shorter side, in pixels"), choices: Framing.sides.map { ($0, $0 == 0 ? L("As it is") : String($0)) }, selection: $settings.remix.framing.side).padding(.bottom, 9)
            turns.padding(.bottom, 9)
            SliderRows(sliders: [ToolSlider(title: L("Closer"), value: $settings.remix.framing.zoom, range: 100...300)])
            ToolNote(L("Move the picture with the mouse to choose what stays in the frame.")).padding(.top, 5)
        }
    }

    private var effects: some View {
        Card {
            EffectGrid(file: library.file, effect: $settings.remix.effect).padding(.bottom, 9)
            SliderRows(sliders: [ToolSlider(title: L("Strength"), value: $settings.remix.strength, range: 5...100)]).disabled(settings.remix.effect == .none)
        }
    }

    private var video: some View {
        Card {
            PieceRows(library: library, deed: .remix).padding(.bottom, 9)
            SliderRows(sliders: [ToolSlider(title: L("Speed"), value: $settings.remix.speed, range: 50...200, step: 5)])
            ToolSwitch(title: L("Without sound"), isOn: $settings.remix.isSilent).padding(.top, 4)
            ToolNote(L("The handles under the video choose the part that stays. Nothing of this changes a photo."), lines: 3).padding(.top, 5)
        }
    }

    // MARK: The frame

    private var shapes: some View {
        HStack(spacing: Self.gap) {
            ForEach(Framing.Shape.allCases, id: \.self) { shape in
                Button { settings.remix.framing.shape = shape } label: { ShapeSign(shape: shape) }
                    .buttonStyle(TileButtonStyle(isChosen: settings.remix.framing.shape == shape))
                    .help(shape.title)
                    .accessibilityLabel(Text(verbatim: shape.title))
                    .accessibilityAddTraits(settings.remix.framing.shape == shape ? .isSelected : [])
            }
        }
    }

    private static let gap: CGFloat = 5

    private var turns: some View {
        ChoiceTiles(choices: [(0, L("Mirror")), (-1, L("Turn left")), (1, L("Turn right"))], columns: 3, isChosen: { $0 == 0 && settings.remix.framing.isMirrored }, choose: { way in
            if way == 0 { settings.remix.framing.isMirrored.toggle() } else { settings.remix.framing.turns = (settings.remix.framing.turns + way + 4) % 4 }
        }) { TileSign(symbol: $0 == 0 ? "arrow.left.and.right.righttriangle.left.righttriangle.right" : $0 < 0 ? "rotate.left" : "rotate.right") }
    }

    // MARK: Fine tuning

    private var tuning: [ToolSlider] {
        func both(_ title: String, _ value: Binding<Double>) -> ToolSlider { ToolSlider(title: title, value: value, range: -100...100, text: { Fmt.signed($0) }) }
        func one(_ title: String, _ value: Binding<Double>) -> ToolSlider { ToolSlider(title: title, value: value, range: 0...100, text: { Fmt.signed($0) }) }
        let tuning = $settings.remix.tuning
        return [both(L("Brightness"), tuning.light), both(L("Contrast"), tuning.contrast), both(L("Colors"), tuning.color), both(L("Warmth"), tuning.warmth), one(L("Sharpness"), tuning.sharpness), one(L("Dark corners"), tuning.shade), one(L("Grain"), tuning.grain)]
    }
}

private extension Drawers.RemixPart {
    var title: String {
        switch self {
        case .frame: return L("Frame")
        case .effect: return L("Effect")
        case .color: return L("Color")
        case .video: return L("Video")
        }
    }
}

extension Framing.Shape {
    /// "4:5". The shape a picture has already has no numbers.
    var title: String { ratio.map { "\(Int($0.across)):\(Int($0.down))" } ?? L("As it is") }
}

extension Framing.Margin {
    var title: String {
        switch self {
        case .none: return L("None")
        case .fog: return L("Fog")
        case .white: return L("White")
        case .black: return L("Black")
        }
    }
}

/// The outline of a shape and its numbers.
private struct ShapeSign: View {
    let shape: Framing.Shape

    var body: some View {
        if let ratio = shape.ratio {
            let most: CGFloat = 20, share = most / CGFloat(max(ratio.across, ratio.down))
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous).strokeBorder(lineWidth: 1.5).frame(width: CGFloat(ratio.across) * share, height: CGFloat(ratio.down) * share).frame(height: most)
                Text(verbatim: shape.title).font(.system(size: 11, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
        } else {
            Image(systemName: "photo").font(.system(size: 16, weight: .medium))
        }
    }
}

// MARK: - Effects

extension Effect {
    var title: String {
        switch self {
        case .none: return L("As it is")
        case .vivid: return L("Vivid")
        case .warm: return L("Warm")
        case .cool: return L("Cool")
        case .drama: return L("Drama")
        case .golden: return L("Golden hour")
        case .cinema: return L("Cinema")
        case .pastel: return L("Pastel")
        case .dream: return L("Dream")
        case .film: return L("Film")
        case .retro: return L("Retro")
        case .sepia: return L("Sepia")
        case .mono: return L("Mono")
        case .silver: return L("Silver")
        case .noir: return L("Noir")
        case .neon: return L("Neon")
        case .tape: return L("Videotape")
        case .flare: return L("Sun flare")
        }
    }
}

/// All effects on the file that is open.
private struct EffectGrid: View {
    let file: FileItem?
    @Binding var effect: Effect

    var body: some View { if let file { Own(file: file, effect: $effect) } else { Grid(image: nil, effect: $effect) } }

    private struct Own: View {
        @ObservedObject var file: FileItem
        @Binding var effect: Effect
        var body: some View { Grid(image: file.thumbnail, effect: $effect) }
    }

    private struct Grid: View {
        let image: NSImage?
        @Binding var effect: Effect
        @StateObject private var pictures = EffectPictures()
        private static let columns = 4, gap: CGFloat = 6

        var body: some View {
            let all = Effect.allCases, width = (Metrics.toolWidth - CGFloat(Self.columns - 1) * Self.gap) / CGFloat(Self.columns), scale = Fit.scale(all.map { Fit.width($0.title, 10.5) }, in: width - 8)
            VStack(spacing: Self.gap) {
                ForEach(0..<(all.count + Self.columns - 1) / Self.columns, id: \.self) { row in
                    HStack(spacing: Self.gap) {
                        ForEach(row * Self.columns..<min(all.count, (row + 1) * Self.columns), id: \.self) { tile(all[$0], scale).frame(width: width) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .onChange(of: image, initial: true) { pictures.show(image?.cgImage(forProposedRect: nil, context: nil, hints: nil)) }
        }

        private func tile(_ one: Effect, _ scale: CGFloat) -> some View {
            Button { effect = one } label: {
                Color.clear
                    .overlay { if let picture = pictures.images[one] { Image(decorative: picture, scale: 2).resizable().aspectRatio(contentMode: .fill) } }
                    .overlay(alignment: .bottom) { PictureWord(text: one.title, scale: scale) }
            }
            .buttonStyle(PictureTileStyle(isChosen: effect == one))
            .accessibilityLabel(Text(verbatim: one.title))
            .accessibilityAddTraits(effect == one ? .isSelected : [])
        }
    }
}
