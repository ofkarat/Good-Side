// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import SwiftUI

/// The sign in the menu bar and the panel under it. The panel is put together from blocks; the picture next to them stands still
/// and shows at once what comes out.
struct MenuPage: View {
    @ObservedObject var settings: Settings
    let desk: Desk
    @Environment(\.room) private var room

    var body: some View {
        GeometryReader { area in
            let column = room.column(in: area.size.width), edge = ((area.size.width - column) / 2).rounded()
            let picture = Metrics.picture(in: column), choices = column - picture - Metrics.part
            HStack(alignment: .top, spacing: 0) {
                // A scroll bar that is always there stands in the gap before the picture.
                PageScroll(width: choices, margin: edge) { MenuBuilder(settings: settings, width: choices) }.frame(width: edge + choices + Metrics.part)
                MenuStage(settings: settings, desk: desk).frame(width: picture).padding(.top, Metrics.pageTop).padding(.bottom, Metrics.pageBottom)
            }
        }
    }
}

// MARK: - The choices

private struct MenuBuilder: View {
    @ObservedObject var settings: Settings
    let width: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        let isOn = settings.showsInMenuBar
        VStack(alignment: .leading, spacing: Metrics.part) {
            Rows { ToggleRow(L("Show in the menu bar"), L("Drag files to the moon, and it opens by itself. The window is not needed"), isOn: $settings.showsInMenuBar) }
            Part(title: L("Ready-made layouts")) {
                Segments(label: L("Ready-made layouts"), choices: [(PanelLayout.Scheme.quick, L("Quick")), (.usual, L("Standard")), (.full, L("Full"))],
                         selection: Binding<PanelLayout.Scheme?>(get: { settings.panel.scheme }, set: { if let new = $0 { settings.panel.choose(new) } }))
            }
            .disabled(!isOn)
            Part(title: L("Blocks")) {
                Card(padding: 0) { ReorderRows(ids: settings.panel.order, name: \.title, move: { settings.panel.move(from: $0, to: $1) }) { line($0) } }
                Text(verbatim: L("Drag a block to change the order.")).font(.system(size: 11.5)).foregroundStyle(palette.secondary.color).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
            .disabled(!isOn)
            Part(title: L("Look")) {
                Rows {
                    theme
                    Divide()
                    ToggleRow(L("Name and buttons at the top"), isOn: $settings.panel.hasHeader)
                }
            }
            .disabled(!isOn)
        }
    }

    /// In a narrow window a long word stands above the list.
    private var theme: some View {
        let isTight = Fit.width(L("Theme"), 13, .medium) > width - 2 * Metrics.rowMargin - Metrics.rowGap - Metrics.field.width
        return VStack(alignment: .trailing, spacing: 0) {
            SettingsRow(title: L("Theme")) { if !isTight { themes } }
            if isTight { themes.padding(.top, -6).padding(.bottom, Metrics.rowGap) }
        }
    }

    private var themes: some View {
        RowEnd { PopUp(label: L("Theme"), choices: [(String?.none, L("Same as the app"))] + AppTheme.allCases.map { ($0.rawValue, $0.title) }, selection: $settings.panel.theme) }
    }

    private func line(_ block: PanelBlock) -> some View {
        let isLast = !settings.panel.canTurnOff(block), isOn = settings.panel.on.contains(block)
        return HStack(spacing: 10) {
            SignTile { Image(systemName: block.symbol).font(.system(size: 13, weight: .medium)) }.opacity(isOn ? 1 : 0.55)
            Text(verbatim: block.title).font(.system(size: 13, weight: .medium)).foregroundStyle((isOn ? palette.text : palette.secondary).color).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            RowToggle(title: block.title, isOn: Binding(get: { isOn }, set: { settings.panel.set(block, $0) }))
                .disabled(isLast)
                .help(isLast ? L("One place to drop files on has to stay") : "")
        }
        .frame(minHeight: Metrics.block)
    }
}

extension PanelBlock {
    var title: String {
        switch self {
        case .blur, .ground, .remix, .gif, .mark: return deeds.first?.title ?? ""
        case .both: return L("Blur and watermark at once")
        case .copies: return L("Finished copies")
        }
    }

    var symbol: String {
        switch self {
        case .blur, .ground, .remix, .gif, .mark: return deeds.first?.symbol ?? ""
        case .both: return "square.on.square"
        case .copies: return "tray.full"
        }
    }
}

// MARK: - The picture

/// A corner of the screen with the menu bar and the panel, always as a whole.
private struct MenuStage: View {
    @ObservedObject var settings: Settings
    let desk: Desk
    @Environment(\.palette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            bar
            FitScale(largest: 0.85) { PanelView(settings: settings, desk: desk) }
                .opacity(settings.showsInMenuBar ? 1 : 0)
                .padding(.horizontal, 8)
                .padding(.top, 7)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Wallpaper())
        .clipShape(shape)
        .overlay(shape.strokeBorder(palette.line.color, lineWidth: 1))
        .allowsHitTesting(false)
        .focusable(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L("This is how it looks")))
    }

    private var bar: some View {
        HStack(spacing: 9) {
            Spacer(minLength: 0)
            if settings.showsInMenuBar { Image(nsImage: AppImages.moon(height: 13)).padding(.horizontal, 7).frame(height: 21).background(.white.opacity(0.24), in: Capsule()) }
            Image(systemName: "wifi").font(.system(size: 11.5, weight: .semibold))
            Text(verbatim: Fmt.time(Self.evening)).monospacedDigit()
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, 11)
        .frame(height: 29)
        .background(.black.opacity(0.26))
    }

    /// On the picture it is always a quarter to ten.
    private static let evening = Calendar.current.date(bySettingHour: 21, minute: 45, second: 0, of: Date()) ?? Date()

    /// Something calm behind the panel, neither light nor dark.
    private struct Wallpaper: View {
        var body: some View {
            Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                context.fill(Path(area), with: .linearGradient(Gradient(colors: [Tone(0x3B5B8C).color, Tone(0x7E6AA8).color, Tone(0xD98C86).color]), startPoint: .zero, endPoint: CGPoint(x: size.width * 0.35, y: size.height)))
                for (row, tone) in [Tone(0x5B5590), Tone(0x443F78), Tone(0x2E2C5C)].enumerated() {
                    let top = size.height * (0.70 + 0.10 * CGFloat(row))
                    context.fill(Path { path in
                        path.move(to: CGPoint(x: 0, y: size.height))
                        for x in stride(from: 0, through: size.width + 8, by: 8) { path.addLine(to: CGPoint(x: x, y: top + 15 * sin(x / 62 + Double(row) * 2.1) + 6 * sin(x / 23 + Double(row)))) }
                        path.addLine(to: CGPoint(x: size.width + 8, y: size.height))
                        path.closeSubpath()
                    }, with: .color(tone.color))
                }
            }
        }
    }
}

/// Draws a view smaller, as large as its place allows.
private struct FitScale<Content: View>: View {
    let largest: CGFloat
    @ViewBuilder let content: () -> Content
    @UIState private var size = CGSize(width: 1, height: 1)

    var body: some View {
        GeometryReader { area in
            let scale = min(largest, area.size.width / size.width, area.size.height / size.height)
            content()
                .fixedSize()
                .background(GeometryReader { inner in Color.clear.onChange(of: inner.size, initial: true) { size = inner.size } })
                .scaleEffect(scale, anchor: .top)
                .frame(width: area.size.width, height: area.size.height, alignment: .top)
        }
    }
}
