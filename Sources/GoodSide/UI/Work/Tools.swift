// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

// What the tools on the pages about the work are put together from.

/// One word with its switch.
struct WordSwitch {
    let title: String
    var isReady = true
    var help = ""
    @Binding var isOn: Bool
}

/// Switches in two columns, all with letters of one size.
struct SwitchGrid: View {
    let switches: [WordSwitch]
    private static let gap: CGFloat = 14

    var body: some View {
        let width = (Metrics.toolWidth - Self.gap) / 2, scale = Fit.scale(switches.map { Fit.width($0.title, 13, .medium) }, in: width - Metrics.toggle.width - 7)
        VStack(spacing: 4) {
            ForEach(0..<(switches.count + 1) / 2, id: \.self) { row in
                HStack(spacing: Self.gap) {
                    cell(row * 2, scale).frame(width: width)
                    if row * 2 + 1 < switches.count { cell(row * 2 + 1, scale).frame(width: width) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func cell(_ number: Int, _ scale: CGFloat) -> some View {
        let item = switches[number]
        return Cell(item: item, scale: scale).disabled(!item.isReady).help(item.help)
    }

    private struct Cell: View {
        let item: WordSwitch
        let scale: CGFloat
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            HStack(spacing: 7) {
                Text(verbatim: item.title).font(.system(size: 13 * scale, weight: .medium)).foregroundStyle((isEnabled ? palette.text : palette.secondary).color).opacity(isEnabled ? 1 : 0.7)
                    .lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
                RowToggle(title: item.title, isOn: item.$isOn)
            }
            .frame(height: Metrics.switchRow)
        }
    }
}

/// A name, a slider and its value in one line. Lines under one another begin and end at the same places.
struct ToolSlider {
    let title: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    var step = 1.0
    /// Percent, unless something else is said.
    var text: ((Double) -> String)?
}

struct SliderRows: View {
    let sliders: [ToolSlider]
    /// The names of other lines in the same card.
    var others: [String] = []

    var body: some View {
        VStack(spacing: Metrics.sliderGap) {
            ForEach(sliders.indices, id: \.self) { ToolLine(title: sliders[$0].title, titles: sliders.map(\.title) + others) { [slider = sliders[$0]] in SliderEnd(slider: slider) } }
        }
    }

    private struct SliderEnd: View {
        let slider: ToolSlider
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let value = slider.value.wrappedValue
            HStack(spacing: 6) {
                ThemeSlider(label: slider.title, value: slider.value, range: slider.range, step: slider.step).opacity(isEnabled ? 1 : 0.5)
                Text(verbatim: slider.text?(value) ?? Fmt.percent(Int(value.rounded()))).font(.system(size: 12)).monospacedDigit().foregroundStyle(palette.secondary.color).lineLimit(1).minimumScaleFactor(0.8).frame(width: Metrics.sliderValue, alignment: .trailing)
            }
        }
    }
}

/// A name and something beside it. "titles": the names of all lines of the card, so that everything beside them begins at one place.
struct ToolLine<Content: View>: View {
    let title: String
    let titles: [String]
    @ViewBuilder let content: () -> Content
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let widths = titles.map { Fit.width($0, 12.5, .medium) }, room = min(widths.max() ?? 0, Metrics.sliderName)
        HStack(spacing: 9) {
            Text(verbatim: title).font(.system(size: 12.5 * Fit.scale(widths, in: room), weight: .medium)).foregroundStyle((isEnabled ? palette.text : palette.secondary).color).opacity(isEnabled ? 1 : 0.7)
                .lineLimit(1).minimumScaleFactor(0.75).frame(width: room, alignment: .leading)
            content().frame(maxWidth: .infinity)
        }
        .frame(height: Metrics.toolLine)
    }
}

/// A square button with a sign or a picture, and a word under it.
struct TileButtonStyle: ButtonStyle {
    static let edge: CGFloat = 4
    var isChosen = false
    var isMain = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isChosen: isChosen, isMain: isMain) }

    private struct Face: View {
        let configuration: Configuration
        let isChosen: Bool
        let isMain: Bool
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @UIState private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous), isLit = isMain && isEnabled
            configuration.label
                .foregroundStyle((isLit ? palette.onText : isEnabled ? palette.text : palette.secondary).color)
                .opacity(isEnabled ? 1 : 0.55)
                .padding(.horizontal, Self.edge)
                .frame(maxWidth: .infinity, minHeight: Metrics.toolTile, maxHeight: Metrics.toolTile)
                .background { if isLit { shape.fill(palette.onFill).brightness(configuration.isPressed ? -0.07 : isHovered ? 0.035 : 0) } else { shape.fill(fill.color) } }
                .overlay { if isChosen { shape.strokeBorder(palette.accent.color, lineWidth: 2) } else if palette.increased { shape.strokeBorder(palette.line.color, lineWidth: 1) } }
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }

        private static let edge = TileButtonStyle.edge
        private var fill: Tone { isEnabled && configuration.isPressed ? palette.buttonPressed : isEnabled && isHovered ? palette.buttonHover : palette.button }
    }
}

/// Things to choose from, side by side: a picture with its word under it, all words with letters of one size. The last one fills its row.
struct ChoiceTiles<Value: Hashable, Face: View>: View {
    let choices: [(value: Value, title: String)]
    let columns: Int
    let isChosen: (Value) -> Bool
    let choose: (Value) -> Void
    @ViewBuilder let picture: (Value) -> Face

    var body: some View {
        let one = (Metrics.toolWidth - CGFloat(columns - 1) * Metrics.gap) / CGFloat(columns), rest = (columns - choices.count % columns) % columns
        // The last one has the room of those that are missing beside it.
        let scale = choices.indices.map { Fit.scale([Fit.width(choices[$0].title, 11.5, .medium)], in: one - 2 * TileButtonStyle.edge + ($0 == choices.count - 1 ? CGFloat(rest) * (one + Metrics.gap) : 0)) }.min() ?? 1
        VStack(spacing: Metrics.gap) {
            ForEach(0..<(choices.count + columns - 1) / columns, id: \.self) { row in
                HStack(spacing: Metrics.gap) {
                    ForEach(row * columns..<min(choices.count, (row + 1) * columns), id: \.self) { number in
                        let choice = choices[number], isLast = number == choices.count - 1
                        Button { choose(choice.value) } label: {
                            VStack(spacing: 4) {
                                picture(choice.value).frame(height: Metrics.tilePicture)
                                Text(verbatim: choice.title).font(.system(size: 11.5 * scale, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(TileButtonStyle(isChosen: isChosen(choice.value)))
                        .frame(maxWidth: isLast ? .infinity : one)
                        .accessibilityLabel(Text(verbatim: choice.title))
                        .accessibilityAddTraits(isChosen(choice.value) ? .isSelected : [])
                    }
                }
            }
        }
    }
}

/// A sign for such a tile.
struct TileSign: View {
    let symbol: String
    var body: some View { Image(systemName: symbol).font(.system(size: 15, weight: .medium)) }
}

/// A button that is a picture; what is chosen has a ring.
struct PictureTileStyle: ButtonStyle {
    var isChosen = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isChosen: isChosen) }

    private struct Face: View {
        let configuration: Configuration
        let isChosen: Bool
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @UIState private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            configuration.label
                .frame(maxWidth: .infinity, minHeight: Metrics.toolTile, maxHeight: Metrics.toolTile)
                .background(palette.field.color)
                .clipShape(shape)
                .brightness(configuration.isPressed ? -0.08 : isHovered && isEnabled ? 0.05 : 0)
                .overlay(shape.strokeBorder(isChosen ? palette.accent.color : palette.line.color, lineWidth: isChosen ? 2.5 : 1))
                .opacity(isEnabled ? 1 : 0.5)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

/// A word on a picture: light, on a shade of its own, so that it is read on any of them.
struct PictureWord: View {
    let text: String
    var scale: CGFloat = 1
    var body: some View {
        Text(verbatim: text).font(.system(size: 10.5 * scale, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 4).padding(.bottom, 4).padding(.top, 12)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.72)], startPoint: .top, endPoint: .bottom))
    }
}

/// What only few people need: it is closed until somebody wants it, and then it stays open.
struct Details<Content: View>: View {
    @ObservedObject var drawers: Drawers
    let drawer: Drawers.Drawer
    let title: String
    /// What is chosen in there now.
    var note = ""
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isOpen = drawers.open.contains(drawer)
        VStack(spacing: 0) {
            Button { if isOpen { drawers.open.remove(drawer) } else { drawers.open.insert(drawer) } } label: {
                HStack(spacing: 6) {
                    Text(verbatim: title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).layoutPriority(1)
                    Text(verbatim: note).font(.system(size: 12)).lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .trailing)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .frame(height: Metrics.details)
            }
            .buttonStyle(WordButtonStyle(tone: \.secondary))
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            if isOpen { content().padding(.top, 2) }
        }
    }
}

/// A few words of explanation on a card with tools.
struct ToolNote: View {
    let text: String
    var lines = 2
    @Environment(\.palette) private var palette

    init(_ text: String, lines: Int = 2) { (self.text, self.lines) = (text, lines) }

    var body: some View {
        Text(verbatim: text).font(.system(size: 12)).foregroundStyle(palette.secondary.color).lineLimit(lines).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One word with its switch, as wide as its card.
struct ToolSwitch: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 7) {
            Text(verbatim: title).font(.system(size: 12.5, weight: .medium)).foregroundStyle((isEnabled ? palette.text : palette.secondary).color).opacity(isEnabled ? 1 : 0.7)
                .lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
            RowToggle(title: title, isOn: $isOn)
        }
        .frame(minHeight: Metrics.switchRow)
    }
}

/// Which part of a video is used, in numbers, and three buttons that take it from where the video stands.
struct PieceRows: View {
    @ObservedObject var library: Library
    let deed: Deed

    var body: some View {
        if let file = library.file, file.kind == .video, file.phase == .ready { Rows(file: file, library: library, deed: deed) } else { Face(words: "–", length: "", buttons: Self.buttons(nil, library, deed)) }
    }

    private struct Rows: View {
        @ObservedObject var file: FileItem
        let library: Library
        let deed: Deed

        var body: some View {
            let cut = file.choice.cut ?? Cut(start: 0, end: file.length)
            Face(words: Fmt.moment(cut.start) + " – " + Fmt.moment(cut.end), length: Fmt.seconds(cut.length), buttons: PieceRows.buttons(file, library, deed))
        }
    }

    private static func buttons(_ file: FileItem?, _ library: Library, _ deed: Deed) -> [Push] {
        [
            Push(title: L("From here"), isReady: file != nil) { if let file { library.cut(file, from: true, deed) } },
            Push(title: L("Up to here"), isReady: file != nil) { if let file { library.cut(file, from: false, deed) } },
            Push(title: L("All of it"), isReady: file?.choice.cut != nil) { if let file { library.useAll(of: file) } },
        ]
    }

    private struct Face: View {
        let words: String, length: String
        let buttons: [Push]
        @Environment(\.palette) private var palette

        var body: some View {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    Text(verbatim: words).font(.system(size: 13, weight: .medium)).monospacedDigit().environment(\.layoutDirection, .leftToRight)
                    Spacer(minLength: 0)
                    Text(verbatim: length).font(.system(size: 12)).monospacedDigit().foregroundStyle(palette.secondary.color)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 18)
                ButtonRow(buttons: buttons)
            }
        }
    }
}

/// A few colors to choose from, and any other. All of them stand equally far from one another, those that come before them too.
struct ColorRow<Before: View>: View {
    @Binding var color: UInt32
    let ready: [UInt32]
    /// The chosen color counts only when this says so.
    var isUsed = true
    @ViewBuilder var before: () -> Before

    var body: some View {
        HStack(spacing: 0) {
            before()
            ForEach(ready, id: \.self) { hex in
                Swatch(fill: AnyShapeStyle(Tone(hex).color), title: L("Color"), isChosen: isUsed && color == hex) { color = hex }
                Spacer(minLength: 4)
            }
            ColorPicker(selection: Binding(get: { Tone(color).color }, set: { color = Tone.hex($0) }), supportsOpacity: false) { Text(verbatim: L("Color")) }.labelsHidden()
        }
    }

}

extension Tone {
    static func hex(_ color: Color) -> UInt32 {
        guard let own = NSColor(color).usingColorSpace(.sRGB) else { return 0 }
        func part(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return part(own.redComponent) << 16 | part(own.greenComponent) << 8 | part(own.blueComponent)
    }
}

/// A round sample of a color. The ring around the chosen one is its state and stays.
struct Swatch: View {
    let fill: AnyShapeStyle
    let title: String
    let isChosen: Bool
    let action: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) { Circle().fill(fill).overlay(Circle().strokeBorder(palette.line.color, lineWidth: 1)).frame(width: Metrics.swatch, height: Metrics.swatch).padding(3).contentShape(Circle()) }
            .buttonStyle(.plain)
            .overlay { if isChosen { Circle().strokeBorder(palette.accent.color, lineWidth: 2) } }
            .opacity(isEnabled ? 1 : 0.5)
            .help(title)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
