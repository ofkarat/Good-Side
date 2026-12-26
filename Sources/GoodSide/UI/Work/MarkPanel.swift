// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What is written, how it looks and where it stands.
struct MarkPanel: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    let drawers: Drawers
    /// The name for a new style is being asked for.
    @UIState private var asksName = false
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.toolGap) {
            Card {
                Segments(label: L("Watermark"), choices: [(false, L("Text")), (true, L("Picture"))], selection: $settings.mark.usesPicture).padding(.bottom, 10)
                // Both take the same room.
                ZStack(alignment: .topLeading) {
                    let usesPicture = settings.mark.usesPicture
                    text.opacity(usesPicture ? 0 : 1).disabled(usesPicture).accessibilityHidden(usesPicture)
                    picture.opacity(usesPicture ? 1 : 0).disabled(!usesPicture).accessibilityHidden(!usesPicture)
                }
            }
            Part(title: L("Look")) {
                Card {
                    ChoiceTiles(choices: Mark.Look.allCases.map { ($0, $0.title) }, columns: 3, isChosen: { settings.mark.has($0) }, choose: { settings.mark.take($0) }) { LookPicture(look: $0) }.padding(.bottom, 9)
                    styles.padding(.bottom, 4)
                    Details(drawers: drawers, drawer: .mark, title: L("Fine tuning")) {
                        SliderRows(sliders: [ToolSlider(title: L("Visibility"), value: $settings.mark.opacity, range: 3...100), ToolSlider(title: L("Size"), value: $settings.mark.size, range: 30...800, step: 5)], others: names).padding(.bottom, Metrics.sliderGap)
                        SliderRows(sliders: [ToolSlider(title: L("Contour"), value: $settings.mark.contour, range: 0...100)], others: names).disabled(settings.mark.usesPicture)
                    }
                }
            }
            Part(title: L("Where")) {
                Card {
                    Segments(label: L("Where"), choices: [(true, L("Everywhere")), (false, L("Once"))], selection: $settings.mark.isPattern).padding(.bottom, 9)
                    SliderRows(sliders: [ToolSlider(title: L("Angle"), value: $settings.mark.angle, range: -90...90, text: { String(Int($0.rounded())) + "°" })], others: names).padding(.bottom, Metrics.sliderGap)
                    ToolLine(title: L("In a video"), titles: names) {
                        PopUp(label: L("In a video"), choices: [(.still, L("Stands")), (.drift, L("Drifts")), (.jump, L("Jumps"))], selection: $settings.mark.motion).frame(height: Metrics.toolLine)
                    }
                    .padding(.bottom, Metrics.sliderGap)
                    // This comes last: the nine places need more room than a slider.
                    if settings.mark.isPattern {
                        SliderRows(sliders: [ToolSlider(title: L("Spacing"), value: $settings.mark.spacing, range: 20...400, step: 5)], others: names)
                    } else {
                        PlaceGrid(place: $settings.mark.place).padding(.top, 5)
                    }
                }
            }
        }
        .sheet(isPresented: $asksName) {
            Themed(settings: settings) {
                NameSheet(title: L("Remember this style"), name: settings.mark.usesPicture ? "" : NameSheet.clean(settings.mark.words)) { name in
                    if let name { settings.marks.append(SavedMark(name: name, mark: settings.mark)) }
                    asksName = false
                }
            }
        }
    }

    private var names: [String] { [L("Visibility"), L("Size"), L("Contour"), L("Angle"), L("In a video"), L("Spacing")] }

    // MARK: A text

    private var text: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextLine(label: L("Text"), hint: L("Your name or @nickname"), text: $settings.mark.text)
            ToolLine(title: L("Font"), titles: [L("Font"), L("Color")]) { PopUp(label: L("Font"), choices: MarkFont.allCases.map { ($0, $0.title) }, selection: $settings.mark.font) }
            ToolLine(title: L("Color"), titles: [L("Font"), L("Color")]) { inks }
        }
    }

    /// By itself, white, black, a few others, and any color.
    private var inks: some View {
        ColorRow(color: Binding(get: { settings.mark.color }, set: { settings.mark.color = $0; settings.mark.ink = .own }), ready: [0xF2B8E6, 0xF7CF7E], isUsed: settings.mark.ink == .own) {
            Swatch(fill: AnyShapeStyle(LinearGradient(stops: [.init(color: .white, location: 0.5), .init(color: .black, location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)), title: L("Automatic"), isChosen: settings.mark.ink == .auto) { settings.mark.ink = .auto }
            Spacer(minLength: 4)
            Swatch(fill: AnyShapeStyle(Color.white), title: L("White"), isChosen: settings.mark.ink == .white) { settings.mark.ink = .white }
            Spacer(minLength: 4)
            Swatch(fill: AnyShapeStyle(Color.black), title: L("Black"), isChosen: settings.mark.ink == .black) { settings.mark.ink = .black }
            Spacer(minLength: 4)
        }
    }

    // MARK: A picture

    private var picture: some View {
        HStack(spacing: 11) {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            ZStack {
                palette.field.color
                if let logo = Logo.image { Image(decorative: logo, scale: 2).resizable().aspectRatio(contentMode: .fit).padding(6) } else { Image(systemName: "photo").font(.system(size: 19, weight: .medium)).foregroundStyle(palette.secondary.color) }
            }
            .frame(width: Metrics.logo.width, height: Metrics.logo.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
            .id(library.logoNumber)
            VStack(alignment: .leading, spacing: 8) {
                PushButton(push: Push(title: Logo.image == nil ? L("Choose…") : L("Change"), action: choose))
                Text(verbatim: L("A PNG with a clear background is best")).font(.system(size: 11.5)).foregroundStyle(palette.secondary.color).lineLimit(2).minimumScaleFactor(0.85)
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        if panel.runModal() == .OK, let url = panel.url { library.takeLogo(url) }
    }

    // MARK: Saved styles

    /// The chosen style of the user's own, and two signs: keep the present one, delete the chosen one.
    private var styles: some View {
        let own = settings.marks.first { $0.mark == settings.mark }
        return HStack(spacing: Metrics.signGap) {
            PopUp(label: L("My styles"), choices: [(UUID?.none, settings.marks.isEmpty ? L("No saved styles yet") : L("My styles"))] + settings.marks.map { ($0.id, $0.name) }, selection: Binding(get: { own?.id }, set: { id in
                if let new = settings.marks.first(where: { $0.id == id }) { settings.mark = new.mark }
            }))
            .disabled(settings.marks.isEmpty)
            RowSign(symbol: "plus", title: L("Remember this style"), isReady: own == nil && library.hasMark) { asksName = true }
            RowSign(symbol: "trash", title: L("Delete"), isReady: own != nil) { settings.marks.removeAll { $0.id == own?.id } }
        }
    }
}

extension Mark.Look {
    var title: String {
        switch self {
        case .quiet: return L("Quiet")
        case .strong: return L("Strong")
        case .corner: return L("In the corner")
        case .signature: return L("Signature")
        case .middle: return L("Across")
        case .walker: return L("Wandering")
        }
    }
}

/// A small page with a style on it: lines instead of letters.
private struct LookPicture: View {
    let look: Mark.Look
    @Environment(\.palette) private var palette

    var body: some View {
        Canvas { context, size in
            var mark = Mark()
            mark.take(look)
            context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4), with: .color(palette.text.color.opacity(0.1)))
            context.clip(to: Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4))
            let color = palette.text.color
            func line(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ strength: Double) {
                var own = context
                own.translateBy(x: x, y: y)
                own.rotate(by: .degrees(-mark.angle))
                own.fill(Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: height / 2), with: .color(color.opacity(strength)))
            }
            switch look {
            case .quiet, .strong:
                let across: CGFloat = look == .quiet ? 17 : 12, down: CGFloat = look == .quiet ? 9 : 6.5
                for row in 0...Int(size.height / down) + 1 { for column in 0...Int(size.width / across) + 1 { line(CGFloat(column) * across + (row % 2 == 0 ? 0 : across / 2), CGFloat(row) * down, look == .quiet ? 9 : 8, 2.2, look == .quiet ? 0.5 : 0.85) } }
            case .corner: line(size.width - 10, size.height - 5, 13, 3, 0.9)
            case .signature:
                // A quick hand.
                var hand = Path()
                hand.move(to: CGPoint(x: size.width / 2 - 13, y: size.height - 7))
                for (x, y) in [(-8.0, -9.0), (-5, 3), (-1, -5), (3, 2), (7, -4), (13, 0)] { hand.addQuadCurve(to: CGPoint(x: size.width / 2 + x, y: size.height - 7 + y / 2), control: CGPoint(x: size.width / 2 + x - 3, y: size.height - 7 + y)) }
                context.stroke(hand, with: .color(color.opacity(0.9)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            case .middle: line(size.width / 2, size.height / 2, 34, 6, 0.55)
            case .walker:
                line(size.width * 0.24, size.height * 0.28, 13, 3, 0.3)
                line(size.width * 0.72, size.height * 0.42, 13, 3, 0.55)
                line(size.width * 0.42, size.height * 0.78, 13, 3, 0.95)
            }
        }
        .frame(width: 52)
        .accessibilityHidden(true)
    }
}

/// Nine places for a single mark.
private struct PlaceGrid: View {
    @Binding var place: Int
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { column in
                        let number = row * 3 + column
                        Button { place = number } label: {
                            Capsule().fill(place == number ? AnyShapeStyle(palette.onFill) : AnyShapeStyle(palette.switchOff.color)).frame(width: place == number ? 34 : 22, height: 8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: L("Where") + " \(number + 1)"))
                        .accessibilityAddTraits(place == number ? .isSelected : [])
                    }
                }
            }
        }
        .frame(height: Metrics.places)
        .background(palette.field.color, in: shape)
        .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
        .opacity(isEnabled ? 1 : 0.55)
        // The upper left corner of a picture is on the left in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}
